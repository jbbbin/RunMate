import Foundation
import Observation
import os

/// 내 러닝 기록을 보관합니다. 끝난 러닝은 이 기기의 파일에 먼저 저장하고, 서버에는 `AppSession`이 이어서 올립니다.
///
/// 방의 내 거리와 통계는 모두 여기 있는 기록에서 계산하므로, 기록만 남아 있으면 숫자가 서로 어긋나지 않습니다.
@MainActor
@Observable
final class RunRecordStore {
    /// 파일에 저장하는 기록 한 건.
    struct Entry: Codable, Identifiable, Equatable {
        /// 러닝 한 번의 번호. 서버 문서 ID로도 써서 두 번 올려도 기록이 겹치지 않습니다.
        let id: String
        var distanceMeters: Double
        var durationSeconds: Int
        var startedAt: Date
        var finishedAt: Date
        var roomIDs: [String]
        var averageHeartRate: Double?
        var isUploaded = false
        /// 이 기록에 해당하는 워치 러닝의 번호. 워치가 같은 러닝을 다시 보내도 두 번 더하지 않게 합니다.
        var watchRunID: String?
        /// 워치의 최종 값을 기다리는 기한. 서버에 올린 거리는 고칠 수 없어서, 그때까지는 올리지 않습니다.
        var awaitsWatchUntil: Date?

        /// 서버에 올릴 차례인지.
        func shouldUpload(at date: Date = .now) -> Bool {
            !isUploaded && (awaitsWatchUntil ?? .distantPast) <= date
        }
    }

    /// 워치의 최종 값을 기다리는 시간(초).
    static let watchGrace: TimeInterval = 24 * 60 * 60

    /// 최근에 끝난 순서.
    private(set) var entries: [Entry]

    private let url: URL
    private static let log = Logger(subsystem: "RunMate", category: "RunRecordStore")

    init(url: URL = .applicationSupportDirectory.appending(path: "RunRecords.json")) {
        self.url = url
        guard let data = try? Data(contentsOf: url) else {
            entries = []
            return
        }
        do {
            entries = try JSONDecoder().decode([Entry].self, from: data)
        } catch {
            // 읽지 못한 파일을 새 기록으로 덮어쓰지 않도록 옆에 옮겨 둡니다.
            Self.log.error("기록 파일을 읽지 못했습니다: \(error)")
            let backup = url.deletingPathExtension().appendingPathExtension("broken-\(Int(Date.now.timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: url, to: backup)
            entries = []
        }
    }

    /// 끝난 러닝을 저장합니다. 거리나 시간이 0이면 기록으로 남기지 않습니다.
    @discardableResult
    func add(_ result: RunResult, id: UUID, roomIDs: [String]) -> Bool {
        let seconds = Int(result.duration.rounded())
        let id = (result.watchRunID ?? id).uuidString
        guard result.distanceMeters.isFinite, result.distanceMeters > 0, seconds > 0,
              !entries.contains(where: { $0.id == id }) else { return false }
        // 워치와 iPhone이 같은 러닝을 따로 쟀는데 워치 기록이 먼저 와 있으면 그것만 남깁니다.
        if result.watchRunID == nil, entries.contains(where: {
            $0.watchRunID != nil && $0.isSameRun(from: result.startedAt, to: result.finishedAt)
        }) { return false }
        entries.append(Entry(
            id: id,
            distanceMeters: result.distanceMeters,
            durationSeconds: seconds,
            startedAt: result.startedAt,
            finishedAt: max(result.finishedAt, result.startedAt),
            roomIDs: roomIDs,
            averageHeartRate: result.averageHeartRate,
            watchRunID: result.watchRunID?.uuidString,
            awaitsWatchUntil: result.awaitsWatch ? .now.addingTimeInterval(Self.watchGrace) : nil
        ))
        sortAndSave()
        return true
    }

    /// 워치가 보낸 러닝을 기록에 넣습니다. iPhone 없이 달린 러닝은 여기로만 들어옵니다. 여러 번 받아도 한 번만 더해집니다.
    /// - Parameter roomIDs: 이 러닝을 더할 방들.
    func receive(_ run: RunSummary, roomIDs: [String]) {
        guard run.isRecordable else { return }
        if let index = entries.firstIndex(where: { $0.id == run.id }) {
            // 함께 달려서 이미 기록한 러닝입니다. 최종 값을 못 받고 끝냈던 것만 고칩니다.
            entries[index].watchRunID = run.id
            if entries[index].awaitsWatchUntil != nil, !entries[index].isUploaded {
                entries[index].distanceMeters = max(run.distanceMeters, entries[index].distanceMeters)
                entries[index].durationSeconds = run.durationSeconds
                entries[index].startedAt = run.startedAt
                entries[index].finishedAt = max(run.finishedAt, run.startedAt)
                entries[index].averageHeartRate = run.averageHeartRate ?? entries[index].averageHeartRate
            }
            entries[index].awaitsWatchUntil = nil
        } else if let index = entries.firstIndex(where: {
            $0.watchRunID == nil && $0.isSameRun(from: run.startedAt, to: run.finishedAt)
        }) {
            // 워치와 연결이 늦어 iPhone도 따로 잰 러닝입니다. 이미 있는 iPhone 기록을 남깁니다.
            entries[index].watchRunID = run.id
        } else {
            entries.append(Entry(
                id: run.id, distanceMeters: run.distanceMeters, durationSeconds: run.durationSeconds,
                startedAt: run.startedAt, finishedAt: max(run.finishedAt, run.startedAt), roomIDs: roomIDs,
                averageHeartRate: run.averageHeartRate, watchRunID: run.id
            ))
        }
        sortAndSave()
    }

    /// 기록에 넣은 워치 러닝의 번호. 최근 것부터 담아 워치에 알려 줍니다.
    var recordedWatchRunIDs: [String] { Array(entries.lazy.compactMap(\.watchRunID).prefix(50)) }

    func markUploaded(_ id: String) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[index].isUploaded = true
        sortAndSave()
    }

    /// 서버에만 있는 기록을 합칩니다. 이 기기에 이미 있는 기록은 그대로 둡니다.
    func merge(_ records: [RunRecord]) {
        let known = Set(entries.map(\.id))
        let new = records.compactMap { record -> Entry? in
            guard let id = record.id, !known.contains(id) else { return nil }
            return Entry(
                id: id, distanceMeters: record.distanceMeters, durationSeconds: record.durationSeconds,
                startedAt: record.startedAt, finishedAt: record.finishedAt, roomIDs: record.roomIDs,
                averageHeartRate: record.averageHeartRate, isUploaded: true
            )
        }
        guard !new.isEmpty else { return }
        entries += new
        sortAndSave()
    }

    /// 기록을 모두 지웁니다. 읽지 못해 옆에 옮겨 둔 파일도 함께 지웁니다.
    func removeAll() {
        entries = []
        let folder = url.deletingLastPathComponent()
        let name = url.deletingPathExtension().lastPathComponent
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.lastPathComponent == url.lastPathComponent || file.lastPathComponent.hasPrefix("\(name).broken-") {
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// 이 방에 더한 내 기록. 방 화면의 통계와 랭킹에 씁니다.
    func records(inRoom roomID: String) -> [RunRecord] {
        entries.filter { $0.roomIDs.contains(roomID) }.map { $0.record(userID: RoomStore.selfID) }
    }

    private func sortAndSave() {
        entries.sort { $0.finishedAt > $1.finishedAt }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(entries).write(to: url, options: .atomic)
        } catch {
            Self.log.error("기록을 저장하지 못했습니다: \(error)")
        }
    }
}

extension RunRecordStore.Entry {
    /// 달린 시간이 짧은 쪽의 절반 넘게 겹치면 같은 러닝으로 봅니다. 한 사람이 동시에 두 번 달릴 수는 없습니다.
    fileprivate func isSameRun(from start: Date, to end: Date) -> Bool {
        let overlap = min(finishedAt, end).timeIntervalSince(max(startedAt, start))
        let shorter = min(finishedAt.timeIntervalSince(startedAt), end.timeIntervalSince(start))
        return overlap > 0 && overlap > shorter / 2
    }

    /// 서버에 올릴 기록. 심박수는 건강 정보라서 뺍니다.
    func uploadRecord(userID: String) -> RunRecord {
        var record = record(userID: userID)
        record.averageHeartRate = nil
        return record
    }

    func record(userID: String) -> RunRecord {
        RunRecord(
            id: id, userID: userID, distanceMeters: distanceMeters, durationSeconds: durationSeconds,
            startedAt: startedAt, finishedAt: finishedAt, roomIDs: roomIDs, averageHeartRate: averageHeartRate
        )
    }
}
