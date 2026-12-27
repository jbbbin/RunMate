#if os(watchOS)
import Foundation
import HealthKit

/// 실제 Apple Watch 센서로 측정하는 구현입니다. (실외 러닝, `HKWorkoutSession` + `HKLiveWorkoutBuilder`)
///
/// - 심박·거리는 빌더 델리게이트에서, 상태 변화(시스템이 건 일시정지 포함)는 세션 델리게이트에서 받습니다.
/// - 델리게이트는 임의 큐에서 호출되므로 `WorkoutDelegateBridge`가 값만 꺼내 `AsyncStream`에 넣고,
///   이 클래스가 메인 액터에서 순서대로 소비합니다.
/// - 경과 시간은 타이머로 세지 않고 빌더의 `elapsedTime(at:)`을 그대로 씁니다.
/// - 종료 순서: `stopActivity` → `.stopped` 수신 → `endCollection` → `finishWorkout`(건강 앱 저장) → `session.end()`.
///
/// - iPhone 앱과의 통로: 세션을 준비하면서 워크아웃 미러링을 엽니다. iPhone 앱이 꺼져 있어도 시스템이 깨워 줍니다.
///   연결이 끊기면 다음에 보낼 때 다시 엽니다. iPhone이 없거나 멀리 있어도 측정에는 영향이 없습니다.
///
/// 타깃 설정 필요: HealthKit 권한(entitlement), Info.plist의 `NSHealthShareUsageDescription`·
/// `NSHealthUpdateUsageDescription`, `WKBackgroundModes = workout-processing`.
@MainActor
final class HealthKitWorkoutProvider: WorkoutProvider {
    var onEvent: (@MainActor (WorkoutEvent) -> Void)?
    var finalCompanionMessage: (@MainActor (WorkoutResult) -> Data?)?

    private let healthStore: HKHealthStore
    private var active: ActiveWorkout?
    private var isEnding = false
    private var stopWaiter: CheckedContinuation<Date, Never>?
    /// 세션을 정리한 뒤에도 마지막 경과 시간을 답하기 위한 값.
    private var lastElapsed: TimeInterval = 0

    /// `.stopped` 전환을 기다리는 최대 시간. 넘기면 요청 시각을 종료 시각으로 쓰고 계속 진행합니다.
    private static let stopTimeout: TimeInterval = 3
    /// 미러링을 다시 열어 보는 최소 간격. iPhone이 계속 없을 때 매번 시도하지 않게 합니다.
    private static let mirroringRetryInterval: TimeInterval = 10
    /// 마지막 메시지 전송을 기다리는 최대 시간. iPhone이 멀리 있어도 종료가 늦어지지 않게 합니다.
    private static let finalMessageTimeout: TimeInterval = 1.5

    init(healthStore: HKHealthStore = HKHealthStore()) {
        self.healthStore = healthStore
    }

    // MARK: WorkoutProvider

    func prepare() async throws {
        guard HKHealthStore.isHealthDataAvailable() else { throw WorkoutError.healthDataUnavailable }
        do {
            try await healthStore.requestAuthorization(toShare: HealthTypes.share, read: HealthTypes.read)
        } catch {
            throw WorkoutError.sessionFailed(error.localizedDescription)
        }
        // 읽기 권한 거부 여부는 HealthKit이 알려주지 않습니다. 저장(쓰기) 권한으로만 판단합니다.
        guard healthStore.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized else {
            throw WorkoutError.authorizationDenied
        }
        // 위 await 사이에 다른 호출이 이미 세션을 만들었으면 그대로 씁니다.
        guard active == nil else { return }

        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .running
        configuration.locationType = .outdoor

        let session: HKWorkoutSession
        do {
            session = try HKWorkoutSession(healthStore: healthStore, configuration: configuration)
        } catch {
            throw WorkoutError.sessionFailed(error.localizedDescription)
        }
        let builder = session.associatedWorkoutBuilder()
        builder.dataSource = HKLiveWorkoutDataSource(healthStore: healthStore, workoutConfiguration: configuration)

        let (stream, continuation) = AsyncStream<RawWorkoutEvent>.makeStream()
        let bridge = WorkoutDelegateBridge(continuation: continuation)
        session.delegate = bridge
        builder.delegate = bridge

        // 델리게이트 큐 → 메인 액터로 넘어오는 유일한 지점입니다. 스트림이라 순서가 보존됩니다.
        let eventTask = Task { [weak self] in
            for await event in stream {
                self?.handle(event, from: session)
            }
        }
        active = ActiveWorkout(session: session, builder: builder, bridge: bridge, eventTask: eventTask)
        lastElapsed = 0

        // 카운트다운 동안 센서를 미리 깨워 첫 심박이 빨리 뜨게 합니다.
        session.prepare()
        // iPhone 앱에 이 세션을 비춥니다. 이때부터 메시지를 주고받을 수 있습니다.
        startMirroring(session)
    }

    func start() async throws {
        try await prepare()
        guard let workout = active else { throw WorkoutError.sessionFailed("세션이 준비되지 않았습니다.") }
        guard !workout.hasBegunCollection else { return }

        let session = workout.session
        let startDate = Date()
        session.startActivity(with: startDate)
        do {
            try await workout.builder.beginCollection(at: startDate)
        } catch {
            if active?.session === session {
                session.end()
                tearDown()
            }
            throw WorkoutError.sessionFailed(error.localizedDescription)
        }
        // 수집을 시작하는 사이에 시스템이 세션을 끝냈다면 `handle`이 이미 정리했습니다.
        guard active?.session === session else {
            throw WorkoutError.sessionFailed("운동 세션이 시작 전에 종료되었습니다.")
        }
        active?.hasBegunCollection = true
    }

    func pause() {
        guard let workout = active, workout.hasBegunCollection, !isEnding else { return }
        workout.session.pause()
    }

    func resume() {
        guard let workout = active, workout.hasBegunCollection, !isEnding else { return }
        workout.session.resume()
    }

    func end() async throws -> WorkoutResult {
        guard let workout = active, workout.hasBegunCollection, !isEnding else {
            throw WorkoutError.sessionFailed("진행 중인 운동이 없습니다.")
        }
        isEnding = true
        defer { isEnding = false }

        let session = workout.session
        let builder = workout.builder

        // 1) 활동을 멈추고 `.stopped` 전환(= 마지막 샘플까지 반영된 시점)을 기다립니다.
        //    시스템이 먼저 멈춘 경우에는 그 시각을 그대로 씁니다.
        let finishedAt: Date
        if let stoppedAt = workout.stoppedAt {
            finishedAt = stoppedAt
        } else {
            let requestedAt = Date()
            session.stopActivity(with: requestedAt)
            finishedAt = await waitForStop(fallback: requestedAt)
        }

        do {
            // 2) 수집 종료 → 3) 운동 저장 → 4) 세션 종료 순서를 지킵니다.
            try await builder.endCollection(at: finishedAt)
            let result = WorkoutResult(
                distanceMeters: builder.statistics(for: HealthTypes.distance)?
                    .sumQuantity()?.doubleValue(for: .meter()) ?? 0,
                duration: builder.elapsedTime(at: finishedAt),
                startedAt: builder.startDate ?? finishedAt,
                finishedAt: finishedAt,
                averageHeartRate: builder.statistics(for: HealthTypes.heartRate)?
                    .averageQuantity()?.doubleValue(for: HealthTypes.beatsPerMinute)
            )
            lastElapsed = result.duration
            // 세션을 닫으면 iPhone과의 통로도 닫히므로, 최종 값은 지금 보냅니다.
            if let data = finalCompanionMessage?(result) {
                await sendFinalMessage(data, over: session)
            }
            _ = try await builder.finishWorkout()
            session.end()
            tearDown()
            return result
        } catch {
            lastElapsed = builder.elapsedTime(at: finishedAt)
            session.end()
            tearDown()
            throw WorkoutError.saveFailed(error.localizedDescription)
        }
    }

    func discard() {
        guard let workout = active, !workout.hasBegunCollection else { return }
        workout.session.end()
        tearDown()
    }

    func elapsedTime(at date: Date) -> TimeInterval {
        guard let workout = active, workout.hasBegunCollection else { return lastElapsed }
        return workout.builder.elapsedTime(at: date)
    }

    // MARK: iPhone 앱과의 통로

    func sendToCompanion(_ data: Data) {
        guard let workout = active else { return }
        let session = workout.session
        guard workout.isMirroring else {
            // 통로가 닫혀 있습니다. 이 메시지는 버리고, 다음 메시지를 위해 다시 열어 봅니다.
            startMirroring(session)
            return
        }
        session.sendToRemoteWorkoutSession(data: data) { [weak self] success, _ in
            guard !success else { return }
            Task { @MainActor in self?.mirroringDidDrop(for: session) }
        }
    }

    private func startMirroring(_ session: HKWorkoutSession) {
        guard let workout = active, workout.session === session, !workout.isMirroring else { return }
        let now = Date()
        if let last = workout.lastMirroringAttempt, now.timeIntervalSince(last) < Self.mirroringRetryInterval { return }
        active?.lastMirroringAttempt = now
        Task { [weak self] in
            do {
                try await session.startMirroringToCompanionDevice()
            } catch {
                return // iPhone이 없거나 닿지 않습니다. 워치는 그대로 혼자 잽니다.
            }
            guard let self, self.active?.session === session else { return }
            self.active?.isMirroring = true
        }
    }

    private func mirroringDidDrop(for session: HKWorkoutSession) {
        guard active?.session === session else { return }
        active?.isMirroring = false
    }

    /// 마지막 메시지를 보내고 전송이 끝나기를 잠깐 기다립니다.
    private func sendFinalMessage(_ data: Data, over session: HKWorkoutSession) async {
        guard active?.session === session, active?.isMirroring == true else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let once = OnceFlag()
            session.sendToRemoteWorkoutSession(data: data) { _, _ in
                if once.claim() { continuation.resume() }
            }
            Task {
                try? await Task.sleep(nanoseconds: UInt64(Self.finalMessageTimeout * 1_000_000_000))
                if once.claim() { continuation.resume() }
            }
        }
    }

    // MARK: 델리게이트 이벤트 처리 (메인 액터)

    private func handle(_ event: RawWorkoutEvent, from session: HKWorkoutSession) {
        // 이미 정리한 이전 세션의 늦은 콜백은 버립니다.
        guard let workout = active, workout.session === session else { return }

        switch event {
        case .stateChanged(let state, let date):
            switch state {
            case .running:
                onEvent?(.stateChanged(.running))
            case .paused:
                onEvent?(.stateChanged(.paused))
            case .stopped, .ended:
                guard workout.stoppedAt == nil else { return }
                guard workout.hasBegunCollection else {
                    // 시작도 하기 전에 시스템이 끝낸 세션은 재사용할 수 없으므로 버립니다.
                    session.end()
                    tearDown()
                    return
                }
                active?.stoppedAt = date
                if stopWaiter != nil {
                    resumeStopWaiter(with: date)
                } else if !isEnding {
                    // 앱이 요청하지 않은 종료. 받은 쪽(RunSession)이 `end()`로 마무리합니다.
                    onEvent?(.stateChanged(.stopped))
                }
            case .notStarted, .prepared:
                break
            @unknown default:
                break
            }
        case .distance(let meters):
            onEvent?(.distance(meters: meters))
        case .heartRate(let bpm):
            onEvent?(.heartRate(bpm: bpm))
        case .failed(let message):
            guard workout.hasBegunCollection else { return } // 시작 전 실패는 `start()`가 throw로 알립니다.
            onEvent?(.failed(.sessionFailed(message)))
        case .companionData(let data):
            onEvent?(.companionData(data))
        case .companionDisconnected:
            mirroringDidDrop(for: session)
        }
    }

    private func waitForStop(fallback: Date) async -> Date {
        if let stoppedAt = active?.stoppedAt { return stoppedAt }
        let timeout = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(Self.stopTimeout * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.resumeStopWaiter(with: fallback)
        }
        let date = await withCheckedContinuation { stopWaiter = $0 }
        timeout.cancel()
        return date
    }

    private func resumeStopWaiter(with date: Date) {
        guard let waiter = stopWaiter else { return }
        stopWaiter = nil
        waiter.resume(returning: date)
    }

    private func tearDown() {
        guard let workout = active else { return }
        active = nil
        workout.bridge.finish()
        workout.eventTask.cancel()
    }
}

// MARK: - 내부 타입

private struct ActiveWorkout {
    let session: HKWorkoutSession
    let builder: HKLiveWorkoutBuilder
    /// 세션·빌더는 델리게이트를 약하게 잡으므로 여기서 붙들고 있습니다.
    let bridge: WorkoutDelegateBridge
    let eventTask: Task<Void, Never>
    var hasBegunCollection = false
    /// 세션이 `.stopped`/`.ended`가 된 시각.
    var stoppedAt: Date?
    /// iPhone 앱에 세션을 비추는 중인지.
    var isMirroring = false
    var lastMirroringAttempt: Date?
}

/// 여러 곳에서 동시에 불러도 처음 한 번만 `true`를 돌려주는 깃발.
nonisolated private final class OnceFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var claimed = false

    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if claimed { return false }
        claimed = true
        return true
    }
}

nonisolated private enum HealthTypes {
    static let distance = HKQuantityType(.distanceWalkingRunning)
    static let heartRate = HKQuantityType(.heartRate)
    static let beatsPerMinute = HKUnit.count().unitDivided(by: .minute())

    static let share: Set<HKSampleType> = [HKObjectType.workoutType()]
    /// 활동 에너지는 화면에 쓰지 않지만, 읽기 권한이 있어야 저장된 운동에 칼로리가 함께 집계됩니다.
    static let read: Set<HKObjectType> = [
        HKObjectType.workoutType(),
        heartRate,
        distance,
        HKQuantityType(.activeEnergyBurned),
    ]
}

/// 델리게이트 큐에서 메인 액터로 넘기는 값. HealthKit 객체는 담지 않습니다.
nonisolated private enum RawWorkoutEvent: Sendable {
    case stateChanged(HKWorkoutSessionState, Date)
    case distance(Double)
    case heartRate(Double)
    case failed(String)
    case companionData(Data)
    case companionDisconnected
}

/// HealthKit 델리게이트 수신 전용 객체입니다. 임의 큐에서 호출되며, 상태 없이 스트림에 값만 흘려보냅니다.
/// (타깃의 기본 격리가 MainActor로 바뀌어도 메인 액터에 묶이지 않도록 `nonisolated`를 명시합니다.)
nonisolated private final class WorkoutDelegateBridge: NSObject, HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate, Sendable {
    private let continuation: AsyncStream<RawWorkoutEvent>.Continuation

    init(continuation: AsyncStream<RawWorkoutEvent>.Continuation) {
        self.continuation = continuation
    }

    func finish() {
        continuation.finish()
    }

    func workoutSession(
        _ workoutSession: HKWorkoutSession,
        didChangeTo toState: HKWorkoutSessionState,
        from fromState: HKWorkoutSessionState,
        date: Date
    ) {
        continuation.yield(.stateChanged(toState, date))
    }

    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        continuation.yield(.failed(error.localizedDescription))
    }

    func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        if collectedTypes.contains(HealthTypes.distance),
           let meters = workoutBuilder.statistics(for: HealthTypes.distance)?
               .sumQuantity()?.doubleValue(for: .meter()) {
            continuation.yield(.distance(meters))
        }
        if collectedTypes.contains(HealthTypes.heartRate),
           let bpm = workoutBuilder.statistics(for: HealthTypes.heartRate)?
               .mostRecentQuantity()?.doubleValue(for: HealthTypes.beatsPerMinute) {
            continuation.yield(.heartRate(bpm))
        }
    }

    func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    func workoutSession(_ workoutSession: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]) {
        for item in data { continuation.yield(.companionData(item)) }
    }

    func workoutSession(_ workoutSession: HKWorkoutSession, didDisconnectFromRemoteDeviceWithError error: Error?) {
        continuation.yield(.companionDisconnected)
    }
}
#endif
