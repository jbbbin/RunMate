import Foundation

/// iPhone이 워치에 알려 주는 "지금 핀한 방의 여정". 두 타깃이 이 파일을 함께 씁니다.
///
/// 러닝을 시작하기 전에도 워치가 같은 도시를 보여 줄 수 있게, 방이나 거리가 바뀔 때마다 WatchConnectivity로 보냅니다.
/// (러닝 중에 주고받는 값은 `RunLinkMessage`입니다.)
struct WatchJourney: Codable, Equatable {
    let roomID: String
    /// 방에 쌓인 거리(m). 지금 달리고 있는 거리는 들어 있지 않습니다.
    let totalMeters: Double

    init(roomID: String, totalMeters: Double) {
        self.roomID = roomID
        self.totalMeters = totalMeters
    }
}

extension WatchJourney {
    private static let version = 1

    /// 두 앱의 버전이 다를 수 있어 버전 번호를 함께 담습니다. 모르는 값이면 `nil`이고, 받은 쪽은 무시합니다.
    init?(context: [String: Any]) {
        guard context["version"] as? Int == Self.version,
              let roomID = context["roomID"] as? String,
              let totalMeters = context["totalMeters"] as? Double,
              totalMeters.isFinite, totalMeters >= 0 else { return nil }
        self.init(roomID: roomID, totalMeters: totalMeters)
    }

    var context: [String: Any] {
        ["version": Self.version, "roomID": roomID, "totalMeters": totalMeters]
    }
}

/// 워치가 기억하는 여정 거리. iPhone이 알려 준 방의 거리가 기준이고, 소식이 오기 전에는 워치가 잰 거리를 더해 둡니다.
struct WatchJourneyProgress: Codable, Equatable {
    private(set) var meters: Double = 0
    /// iPhone에서 마지막으로 받은 값. 아직 받은 적이 없으면 `nil`.
    private(set) var received: WatchJourney?

    init(meters: Double = 0, received: WatchJourney? = nil) {
        self.meters = meters.isFinite ? max(meters, 0) : 0
        self.received = received
    }

    /// iPhone이 보낸 값으로 맞춥니다.
    ///
    /// 워치 앱을 켤 때마다 마지막 값이 다시 들어옵니다. 이미 반영한 값이면 그 뒤에 워치로 달린 거리를 지우지 않게 무시합니다.
    mutating func receive(_ journey: WatchJourney) {
        guard journey != received else { return }
        received = journey
        meters = journey.totalMeters
    }

    /// 워치로 잰 러닝을 더합니다.
    ///
    /// iPhone도 같은 러닝을 방에 더해서 알려 줍니다. 그 소식이 먼저 와 있을 수 있어서, 더하지 않고 큰 쪽을 골라 두 번 세지 않습니다.
    /// - Parameter start: 러닝을 시작할 때의 값.
    mutating func finishRun(startedFrom start: WatchJourneyProgress, runMeters: Double) {
        guard runMeters.isFinite, runMeters > 0 else { return }
        // 달리는 사이에 핀한 방이 바뀌었으면 새 방의 거리는 iPhone이 알려 줍니다.
        guard received?.roomID == start.received?.roomID else { return }
        meters = max(meters, start.meters + runMeters)
    }
}
