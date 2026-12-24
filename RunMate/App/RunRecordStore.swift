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
        var minuteMeters: [Double]?
        var isUploaded = false
    }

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
        guard result.distanceMeters.isFinite, result.distanceMeters > 0, seconds > 0,
              !entries.contains(where: { $0.id == id.uuidString }) else { return false }
        entries.append(Entry(
            id: id.uuidString,
            distanceMeters: result.distanceMeters,
            durationSeconds: seconds,
            startedAt: result.startedAt,
            finishedAt: max(result.finishedAt, result.startedAt),
            roomIDs: roomIDs,
            averageHeartRate: result.averageHeartRate,
            minuteMeters: result.minuteMeters
        ))
        sortAndSave()
        return true
    }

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
                averageHeartRate: record.averageHeartRate, minuteMeters: record.minuteMeters, isUploaded: true
            )
        }
        guard !new.isEmpty else { return }
        entries += new
        sortAndSave()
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
    /// 서버에 올릴 기록. 심박수는 건강 정보라서 뺍니다.
    func uploadRecord(userID: String) -> RunRecord {
        var record = record(userID: userID)
        record.averageHeartRate = nil
        return record
    }

    func record(userID: String) -> RunRecord {
        RunRecord(
            id: id, userID: userID, distanceMeters: distanceMeters, durationSeconds: durationSeconds,
            startedAt: startedAt, finishedAt: finishedAt, roomIDs: roomIDs, averageHeartRate: averageHeartRate,
            minuteMeters: minuteMeters
        )
    }
}
