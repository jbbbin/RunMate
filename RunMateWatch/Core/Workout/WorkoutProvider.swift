import Foundation

/// 운동 측정 백엔드의 경계입니다. 실제 구현은 `HealthKitWorkoutProvider`,
/// 프리뷰·데모용은 `SimulatedWorkoutProvider`입니다. UI는 이 타입을 직접 쓰지 않고 `RunSession`만 봅니다.
///
/// 호출 순서: `prepare()` → `start()` → (`pause()` ⇄ `resume()`) → `end()`.
/// 시작 전에 그만두려면 `discard()`. 한 번 끝난 뒤에는 같은 인스턴스로 다시 `prepare()`부터 시작할 수 있습니다.
@MainActor
protocol WorkoutProvider: AnyObject {
    /// 측정 이벤트 콜백. 구현체는 반드시 메인 액터에서, 발생 순서대로 호출합니다.
    var onEvent: (@MainActor (WorkoutEvent) -> Void)? { get set }

    /// 권한을 확인·요청하고 센서를 미리 깨웁니다(카운트다운 동안 호출). 여러 번 불러도 안전합니다.
    func prepare() async throws
    /// 측정을 시작합니다. `prepare()`를 건너뛰었다면 내부에서 먼저 수행합니다.
    /// 정상 반환하면 측정 중이며, 이후 상태 변화는 `onEvent`로 옵니다.
    func start() async throws
    /// 일시정지를 요청합니다. 실제 전환은 `.stateChanged(.paused)` 이벤트로 확인합니다.
    func pause()
    /// 재개를 요청합니다. 실제 전환은 `.stateChanged(.running)` 이벤트로 확인합니다.
    func resume()
    /// 측정을 끝내고 결과를 저장한 뒤 최종 값을 돌려줍니다. 일시정지 중에도 호출할 수 있습니다.
    func end() async throws -> WorkoutResult
    /// 시작 전(준비만 한 상태)의 세션을 저장 없이 버립니다.
    func discard()
    /// `date` 시점의 운동 경과 시간(초). 일시정지 구간은 빠집니다. 시작 전에는 0.
    func elapsedTime(at date: Date) -> TimeInterval

    // MARK: iPhone 앱과의 통로 (워크아웃 미러링)

    /// 준비된 세션이 있는 동안 iPhone 앱으로 데이터를 보냅니다. 연결되어 있지 않으면 조용히 버립니다.
    /// iPhone이 보낸 데이터는 `.companionData` 이벤트로 옵니다.
    func sendToCompanion(_ data: Data)
    /// `end()`가 최종 값을 구한 뒤, 세션을 닫기 직전에 불립니다. 돌려준 데이터를 iPhone 앱으로 마지막으로 보냅니다.
    /// (세션을 닫으면 통로도 닫히므로, 최종 값은 이때만 보낼 수 있습니다.)
    var finalCompanionMessage: (@MainActor (WorkoutResult) -> Data?)? { get set }
}

/// 측정 중 상태. 시스템이 바꾼 경우(워터락·버튼 동시 누름 일시정지 등)에도 이 값으로 전달됩니다.
enum WorkoutState: Equatable, Sendable {
    case running
    case paused
    /// 앱이 요청하지 않았는데 세션이 멈춘 경우 포함. 받은 쪽은 `end()`로 마무리해야 합니다.
    case stopped
}

enum WorkoutEvent: Equatable, Sendable {
    case stateChanged(WorkoutState)
    /// 이번 운동의 누적 거리(m).
    case distance(meters: Double)
    /// 가장 최근 심박수(bpm).
    case heartRate(bpm: Double)
    /// 세션이 더 진행될 수 없는 오류.
    case failed(WorkoutError)
    /// iPhone 앱이 보낸 데이터(일시정지·종료 같은 버튼 조작).
    case companionData(Data)
}

/// `end()`가 돌려주는 최종 값입니다.
struct WorkoutResult: Equatable, Sendable {
    var distanceMeters: Double
    /// 일시정지를 뺀 운동 시간(초).
    var duration: TimeInterval
    var startedAt: Date
    var finishedAt: Date
    var averageHeartRate: Double?
}

/// UI에 그대로 보여줄 수 있는 운동 오류입니다. `RunSession.failure`로 노출됩니다.
enum WorkoutError: Error, Equatable, Sendable {
    /// 이 기기에서 건강 데이터를 쓸 수 없음.
    case healthDataUnavailable
    /// 사용자가 운동 기록 저장 권한을 허용하지 않음.
    case authorizationDenied
    /// 세션을 시작하지 못했거나 도중에 실패함.
    case sessionFailed(String)
    /// 운동은 끝났지만 건강 앱 저장에 실패함. 워치 로컬 기록은 남습니다.
    case saveFailed(String)

    /// 화면에 보여줄 짧은 안내 문구.
    var message: String {
        switch self {
        case .healthDataUnavailable: return "이 기기에서는 건강 데이터를 사용할 수 없어요."
        case .authorizationDenied: return "운동을 기록하려면 건강 데이터 접근을 허용해 주세요."
        case .sessionFailed: return "운동을 측정할 수 없어요. 다시 시도해 주세요."
        case .saveFailed: return "건강 앱에 기록을 저장하지 못했어요."
        }
    }
}

extension WorkoutError: LocalizedError {
    var errorDescription: String? { message }
}
