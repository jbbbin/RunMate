#if DEBUG
import Foundation

/// 시뮬레이터 스크린샷 검증용 진입점 (Debug 빌드 전용).
/// `-RunMateScreen <start|countdown|running|controls|paused|arrival|summary>` 로 특정 화면을 미리보기 세션으로 바로 띄우고,
/// `-RunMateJourneyKM <km>` 로 여정 위치(배경)를 바꿉니다. 예: `-RunMateScreen arrival -RunMateJourneyKM 1480` → 사하라 사막 도착.
enum DebugScreen: String {
    case start, countdown, running, controls, paused, arrival, summary

    static let current: DebugScreen? = value(after: "-RunMateScreen").flatMap(DebugScreen.init(rawValue:))

    private static let journeyKilometers: Double? = value(after: "-RunMateJourneyKM").flatMap(Double.init)

    private static func value(after flag: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    @MainActor
    func makeSession() -> RunSession {
        // 도착 화면은 체크포인트 2km 전에서 5.28km를 달려 막 넘어선 상태, 나머지는 해당 구간 안쪽.
        let arrivalBase = (Self.journeyKilometers ?? 30) * 1_000 - 2_000
        let insideBase = (Self.journeyKilometers ?? 0) * 1_000 + 3_000
        switch self {
        case .start, .countdown: return .preview(phase: .idle, baseJourneyMeters: insideBase)
        case .running, .controls: return .preview(phase: .running, baseJourneyMeters: insideBase)
        case .paused: return .preview(phase: .paused, baseJourneyMeters: insideBase)
        case .arrival: return .preview(phase: .running, baseJourneyMeters: arrivalBase)
        case .summary: return .preview(phase: .finished, baseJourneyMeters: insideBase)
        }
    }
}
#endif
