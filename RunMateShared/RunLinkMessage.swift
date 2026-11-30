import Foundation

/// iPhone 앱과 워치 앱이 러닝 중에 주고받는 메시지입니다. 두 타깃이 이 파일을 함께 씁니다.
///
/// 통로는 HealthKit 워크아웃 미러링(`HKWorkoutSession.sendToRemoteWorkoutSession`)입니다.
/// 서버를 거치지 않으며, 워치가 러닝을 재고 iPhone은 그 값을 받아 화면에 보여 줍니다.
/// - 워치 → iPhone: `status` (지금 상태와 측정값)
/// - iPhone → 워치: `command` (iPhone 화면에서 누른 버튼)
enum RunLinkMessage: Codable, Equatable {
    case status(RunLinkStatus)
    case command(RunLinkCommand)
}

/// 워치가 알려 주는 러닝의 현재 상태.
struct RunLinkStatus: Codable, Equatable {
    enum Phase: String, Codable {
        /// 3·2·1을 세는 중. 아직 기록은 시작되지 않았습니다.
        case countdown
        case running
        case paused
        /// 러닝이 끝났습니다. 이 메시지의 거리·시간이 최종 값입니다.
        case ended
    }

    /// 러닝 한 번마다 새로 만드는 번호. 이미 끝난 러닝의 메시지가 늦게 와도 새 러닝으로 착각하지 않게 합니다.
    var runID: UUID
    var phase: Phase
    /// `countdown`일 때 시작까지 남은 시간(초). 그 밖에는 `nil`.
    var countdownRemaining: TimeInterval?
    /// 워치 기준으로 흐른 러닝 시간(초). 일시정지한 시간은 빠져 있습니다.
    var elapsed: TimeInterval
    var distanceMeters: Double
    /// 분당 심박수. 아직 측정 전이면 `nil`.
    var heartRate: Double?
    /// 보낼 때마다 1씩 커집니다. 순서가 뒤바뀌어 늦게 도착한 옛 메시지를 버리는 데 씁니다.
    var sequence: Int
}

/// iPhone 화면에서 누른 버튼. 워치가 받아서 자기 버튼을 누른 것처럼 처리합니다.
enum RunLinkCommand: String, Codable {
    case pause
    case resume
    case end
}

/// 메시지를 `Data`로 바꾸고 되돌립니다.
///
/// 두 앱의 버전이 다를 수 있으므로 봉투에 버전 번호를 함께 담습니다.
/// 모르는 버전이거나 풀 수 없는 데이터는 `nil`로 돌려주고, 받은 쪽은 그냥 무시합니다.
enum RunLinkCodec {
    static let version = 1

    private struct Envelope: Codable {
        var version: Int
        var message: RunLinkMessage
    }

    static func encode(_ message: RunLinkMessage) -> Data? {
        try? JSONEncoder().encode(Envelope(version: version, message: message))
    }

    static func decode(_ data: Data) -> RunLinkMessage? {
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
              envelope.version == version else { return nil }
        return envelope.message
    }
}
