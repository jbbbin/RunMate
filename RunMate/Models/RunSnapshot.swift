import Foundation
import os

/// 달리는 중인 러닝을 잠깐씩 저장해 두는 값. 앱이 갑자기 꺼져도 여기까지는 되살릴 수 있습니다.
struct RunSnapshot: Codable, Equatable {
    /// 러닝 한 번의 번호. 되살린 뒤에도 그대로 써서 같은 러닝이 두 번 저장되지 않습니다.
    var id: UUID
    var journey: RunJourney
    var startedAt: Date
    /// 마지막으로 저장한 시각. 이어 달리지 않으면 이때 끝난 것으로 봅니다.
    var savedAt: Date
    var distanceMeters: Double
    /// 일시정지한 시간을 뺀 러닝 시간(초).
    var elapsed: TimeInterval
}

/// `RunSnapshot`을 보관하는 파일. 러닝이 끝나면 지웁니다.
struct RunSnapshotFile {
    var url: URL = .applicationSupportDirectory.appending(path: "ActiveRun.json")
    private static let log = Logger(subsystem: "RunMate", category: "RunSnapshotFile")

    func load() -> RunSnapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        do {
            return try JSONDecoder().decode(RunSnapshot.self, from: data)
        } catch {
            Self.log.error("저장해 둔 러닝을 읽지 못했습니다: \(error)")
            return nil
        }
    }

    func save(_ snapshot: RunSnapshot) {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(snapshot).write(to: url, options: .atomic)
        } catch {
            Self.log.error("달리는 중인 러닝을 저장하지 못했습니다: \(error)")
        }
    }

    func clear() {
        try? FileManager.default.removeItem(at: url)
    }
}
