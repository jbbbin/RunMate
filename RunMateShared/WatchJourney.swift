import Foundation

/// iPhone이 워치에 알려 주는 "지금 핀한 방의 여정". 두 타깃이 이 파일을 함께 씁니다.
///
/// 러닝을 시작하기 전에도 워치가 같은 도시를 보여 줄 수 있게, 방이나 거리가 바뀔 때마다 WatchConnectivity로 보냅니다.
/// (러닝 중에 주고받는 값은 `RunLinkMessage`입니다.)
struct WatchJourney: Codable, Equatable {
    /// 핀한 방.
    let roomID: String
    /// 핀한 방에 쌓인 거리(m). 지금 달리고 있는 거리는 들어 있지 않습니다.
    let totalMeters: Double
    /// 참여한 모든 방. iPhone 없이 달린 러닝을 나중에 어느 방에 더할지 정하는 데 씁니다.
    var roomIDs: [String] = []
    /// iPhone이 이미 기록에 넣은 워치 러닝(최근 것만). 워치는 이 러닝을 "아직 못 보낸 기록"에서 뺍니다.
    var recordedRunIDs: [String] = []

    var isValid: Bool { totalMeters.isFinite && totalMeters >= 0 }
}

/// 워치가 기억하는 여정 거리. iPhone이 알려 준 방의 거리에, 아직 iPhone에 더해지지 않은 워치 러닝을 얹어 보여 줍니다.
struct WatchJourneyProgress: Codable, Equatable {
    /// iPhone에서 마지막으로 받은 값. 아직 받은 적이 없으면 `nil`.
    private(set) var received: WatchJourney?
    /// iPhone이 기록에 넣었다고 알려 올 때까지 워치가 갖고 있는 러닝(오래된 순).
    private(set) var pendingRuns: [RunSummary] = []

    /// 핀한 방에 쌓인 거리(m).
    var meters: Double {
        // 어느 방에 더할 러닝인지는 달렸을 때의 방으로 정하므로, 그 뒤에 핀한 새 방에는 얹지 않습니다.
        let counted = pendingRuns.filter { run in
            guard let received, let roomIDs = run.roomIDs else { return true }
            return roomIDs.contains(received.roomID)
        }
        return counted.reduce(received?.totalMeters ?? 0) { $0 + $1.distanceMeters }
    }

    init(received: WatchJourney? = nil) {
        self.received = received
    }

    /// iPhone이 보낸 값으로 맞춥니다. 같은 값이 여러 번 와도 결과가 같습니다.
    mutating func receive(_ journey: WatchJourney) {
        guard journey.isValid else { return }
        received = journey
        pendingRuns.removeAll { journey.recordedRunIDs.contains($0.id) }
    }

    /// 워치로 잰 러닝을 더하고, iPhone에 보낼 때까지 갖고 있습니다.
    /// 함께 달렸다면 iPhone이 이미 기록에 넣었다고 알려 왔을 수 있습니다. 그때는 방의 거리에 들어 있으므로 더하지 않습니다.
    mutating func finishRun(_ run: RunSummary) {
        guard run.isRecordable, received?.recordedRunIDs.contains(run.id) != true,
              !pendingRuns.contains(where: { $0.id == run.id }) else { return }
        var run = run
        run.roomIDs = received?.roomIDs
        pendingRuns.append(run)
    }
}

/// WatchConnectivity가 나르는 `[String: Any]`로 바꾸고 되돌립니다.
///
/// 두 앱의 버전이 다를 수 있어 버전 번호를 함께 담습니다. 모르는 버전이거나 풀 수 없는 값은 `nil`이고, 받은 쪽은 무시합니다.
enum WatchPayload {
    private static let version = 1

    static func encode(_ value: some Encodable) -> [String: Any]? {
        (try? JSONEncoder().encode(value)).map { ["version": version, "data": $0] }
    }

    static func decode<Value: Decodable>(_ type: Value.Type, from payload: [String: Any]) -> Value? {
        guard payload["version"] as? Int == version, let data = payload["data"] as? Data else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
