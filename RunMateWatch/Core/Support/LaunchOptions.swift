import Foundation

/// 시뮬레이터 데모용 실행 인자를 읽는 유일한 곳입니다. (Xcode Scheme ▸ Run ▸ Arguments)
/// 인자가 없으면 시뮬레이터에서도 실제 HealthKit 측정을 씁니다.
struct LaunchOptions: Equatable, Sendable {
    /// `-RunMateDemoWorkout`: 가짜 측정기를 빠른 배속으로 씁니다.
    static let demoWorkoutArgument = "-RunMateDemoWorkout"
    /// `-RunMateResetJourney`: 실행할 때 저장된 여정 진행을 지웁니다.
    static let resetJourneyArgument = "-RunMateResetJourney"
    /// 데모 배속. 6'00"/km 기준으로 서울→수원(30km)에 약 12초가 걸립니다.
    /// 여정이 이미 진행된 상태면 다음 체크포인트가 멀어지므로 `-RunMateResetJourney`와 함께 쓰세요.
    static let demoSpeedMultiplier: Double = 900

    var usesDemoWorkout: Bool
    var resetsJourney: Bool

    init(usesDemoWorkout: Bool = false, resetsJourney: Bool = false) {
        self.usesDemoWorkout = usesDemoWorkout
        self.resetsJourney = resetsJourney
    }

    init(arguments: [String]) {
        self.init(
            usesDemoWorkout: arguments.contains(Self.demoWorkoutArgument),
            resetsJourney: arguments.contains(Self.resetJourneyArgument)
        )
    }

    /// 현재 프로세스의 실행 인자에서 읽은 값.
    static let current = LaunchOptions(arguments: ProcessInfo.processInfo.arguments)
}
