import Foundation
#if os(watchOS)
import WatchKit
#endif

/// 러닝 중 햅틱을 울릴 순간들입니다.
enum RunHapticEvent: Equatable, Sendable {
    case start
    case pause
    case resume
    case end
    case checkpointArrival
}

/// 햅틱 출력 경계입니다. `RunSession`만 호출하며, 화면 코드는 햅틱을 직접 울리지 않습니다.
@MainActor
protocol RunHaptics {
    func play(_ event: RunHapticEvent)
}

/// 아무것도 울리지 않는 구현(프리뷰·테스트용).
struct SilentRunHaptics: RunHaptics {
    nonisolated init() {}
    func play(_ event: RunHapticEvent) {}
}

#if os(watchOS)
/// Apple Watch Taptic Engine으로 울리는 구현입니다. 햅틱 종류는 여기 한 곳에서만 정합니다.
struct WatchRunHaptics: RunHaptics {
    func play(_ event: RunHapticEvent) {
        let type: WKHapticType
        switch event {
        case .start, .resume: type = .start
        case .pause, .end: type = .stop
        case .checkpointArrival: type = .success
        }
        WKInterfaceDevice.current().play(type)
    }
}
#endif
