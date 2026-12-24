import Foundation
import Observation

/// 워치 러닝 한 판의 상태를 모두 가진, 화면이 관찰하는 단 하나의 객체입니다.
///
/// 화면 흐름과 호출:
/// START 탭 → `prepare()`(권한·센서 준비) → 3-2-1 카운트다운 → `start()` → 러닝 화면(`pause()`/`resume()`)
/// → `end()` → `phase == .finished(summary)`로 "오늘의 기록" → 완료 탭 → `reset()`.
/// 카운트다운 도중 취소하면 `reset()`을 불러 준비해 둔 세션을 버립니다.
///
/// iPhone 앱과는 러닝 중에 상태를 주고받습니다(`RunLinkMessage`). 워치가 재는 값을 iPhone 러닝 화면이 그대로 보여 주고,
/// iPhone에서 누른 일시정지·종료는 워치의 같은 버튼을 누른 것처럼 처리합니다. iPhone이 없어도 워치는 혼자 잽니다.
///
/// 측정 백엔드(`WorkoutProvider`)·저장소(`JourneyProgressStore`)·동기화(`RunSyncing`)는 주입받습니다.
/// 앱에서는 `RunSession.live()`, 프리뷰에서는 `RunSession.preview(...)`를 쓰세요.
@MainActor
@Observable
final class RunSession {
    enum Phase: Equatable, Sendable {
        /// 시작 전(홈·카운트다운).
        case idle
        case running
        /// 사용자가 멈췄거나 시스템이 멈춘 상태(버튼 동시 누름 등). 경과 시간은 흐르지 않습니다.
        case paused
        /// 종료됨. 요약 화면에 쓸 기록이 들어 있습니다.
        case finished(RunSummary)
    }

    // MARK: 화면이 읽는 상태

    private(set) var phase: Phase = .idle
    /// 이번 러닝에서 달린 거리(m). 종료 후에도 `reset()` 전까지 유지됩니다.
    private(set) var distanceMeters: Double = 0
    /// 실시간 심박수(bpm). 첫 샘플이 오기 전에는 nil.
    private(set) var heartRate: Double?
    /// 화면에 띄울 문제(권한 거부, 세션 실패, 저장 실패). 없으면 nil. `dismissFailure()`로 닫습니다.
    private(set) var failure: WorkoutError?
    /// `end()`가 운동을 저장하는 중이면 true. 종료 버튼 비활성화·로딩 표시에 씁니다.
    private(set) var isEnding = false

    /// 여정 전체 누적 거리(m) = 이번 러닝 전까지 쌓인 거리 + 이번 러닝 거리.
    var journeyMeters: Double { base.meters + distanceMeters }
    /// 여정 위 현재 위치(현재·다음 체크포인트, 진행률, 남은 거리). 배경은 `position.current.backgroundAssetName`.
    var position: JourneyRoute.Position { JourneyRoute.position(atTotalMeters: journeyMeters) }
    /// 지금 보여줘야 할 체크포인트 도착 축하. 화면이 다 보여준 뒤 `acknowledgeArrival()`을 부릅니다.
    /// 한 번에 여러 곳을 지나면 경로 순서대로 하나씩 나오며, 각 체크포인트는 한 번만 나옵니다.
    var pendingArrival: JourneyCheckpoint? { arrivalQueue.first }
    /// 측정 중(running 또는 paused)인지.
    var isActive: Bool { phase == .running || phase == .paused }
    /// 종료된 러닝의 요약. `phase`가 `.finished`일 때만 값이 있습니다.
    var summary: RunSummary? {
        if case .finished(let summary) = phase { return summary }
        return nil
    }

    // MARK: 내부 상태

    private let provider: any WorkoutProvider
    private let store: any JourneyProgressStore
    private let sync: any RunSyncing
    private let haptics: any RunHaptics

    /// 이번 러닝 시작 전까지 쌓인 여정 거리. 러닝을 시작하면 끝날 때까지 바꾸지 않습니다.
    private var base: WatchJourneyProgress
    private var arrivalQueue: [JourneyCheckpoint] = []
    /// 이미 도착 처리한 마지막 체크포인트의 인덱스. 이 뒤의 것만 새 도착으로 알립니다.
    @ObservationIgnored private var announcedIndex: Int
    @ObservationIgnored private var isPrepared = false
    @ObservationIgnored private var isStarting = false
    /// `reset()`이 진행 중인 `prepare()`를 무효화하기 위한 세대 번호.
    @ObservationIgnored private var generation = 0
    /// iPhone 앱에 알리는 이번 러닝의 번호. 준비할 때마다 새로 만듭니다.
    @ObservationIgnored private var linkRunID = UUID()
    /// iPhone 앱으로 보낸 상태 메시지의 일련번호.
    @ObservationIgnored private var linkSequence = 0
    /// iPhone 앱에 이번 러닝(카운트다운 포함)을 알린 적이 있는지.
    @ObservationIgnored private var hasAnnouncedToCompanion = false

    init(
        provider: any WorkoutProvider,
        store: any JourneyProgressStore,
        sync: any RunSyncing = LocalOnlyRunSync(),
        haptics: any RunHaptics = SilentRunHaptics()
    ) {
        self.provider = provider
        self.store = store
        self.sync = sync
        self.haptics = haptics
        self.base = store.progress
        self.announcedIndex = JourneyRoute.currentIndex(atTotalMeters: store.progress.meters)
        provider.onEvent = { [weak self] event in self?.handle(event) }
        provider.finalCompanionMessage = { [weak self] result in self?.finalStatusData(for: result) }
        sync.onJourney = { [weak self] journey in self?.receive(journey) }
        reconnectToPhone()
    }

    // MARK: 화면이 부르는 동작

    /// 권한을 요청하고 센서를 준비합니다. START를 누른 직후(카운트다운 전)에 부릅니다.
    /// - Returns: 준비 성공 여부. 실패하면 `failure`에 이유가 들어가고 `phase`는 `.idle`로 남습니다.
    @discardableResult
    func prepare() async -> Bool {
        guard phase == .idle, !isStarting else { return false }
        let token = generation
        failure = nil
        updateBase()

        do {
            try await provider.prepare()
        } catch {
            if token == generation { failure = Self.workoutError(from: error) }
            return false
        }
        guard token == generation else {
            // 준비하는 사이 `reset()`으로 취소됐습니다. 깨워 둔 세션을 버립니다.
            if phase == .idle, !isStarting, !isPrepared { provider.discard() }
            return false
        }
        isPrepared = true
        linkRunID = UUID()
        linkSequence = 0
        hasAnnouncedToCompanion = false
        return true
    }

    /// 카운트다운을 시작했음을 iPhone 앱에 알립니다. `prepare()`가 성공한 직후, 카운트다운 화면을 띄울 때 부릅니다.
    /// iPhone 앱이 켜져 있으면 같은 숫자를 세는 화면이 뜹니다.
    func announceCountdown(seconds: TimeInterval) {
        guard phase == .idle, isPrepared else { return }
        sendStatus(.countdown, countdownRemaining: seconds)
    }

    /// 측정을 시작합니다(카운트다운이 끝난 뒤). `prepare()`를 건너뛰었다면 먼저 수행합니다.
    /// - Returns: 시작 성공 여부. 실패하면 `failure`에 이유가 들어가고 `phase`는 `.idle`로 남습니다.
    @discardableResult
    func start() async -> Bool {
        guard phase == .idle, !isStarting else { return false }
        if !isPrepared {
            guard await prepare() else { return false }
            guard phase == .idle, !isStarting else { return false }
        }
        isStarting = true
        defer { isStarting = false }
        failure = nil
        clearLiveValues()

        do {
            try await provider.start()
        } catch {
            isPrepared = false
            phase = .idle
            clearLiveValues()
            failure = Self.workoutError(from: error)
            return false
        }
        beginRunningIfNeeded()
        return true
    }

    /// 일시정지를 요청합니다. `phase`는 측정기가 실제로 멈췄다고 알려올 때 `.paused`로 바뀝니다.
    func pause() {
        guard phase == .running, !isEnding else { return }
        provider.pause()
    }

    /// 재개를 요청합니다. `phase`는 측정기가 실제로 재개됐다고 알려올 때 `.running`으로 바뀝니다.
    func resume() {
        guard phase == .paused, !isEnding else { return }
        provider.resume()
    }

    /// 러닝을 끝냅니다. 건강 앱에 운동을 저장하고, 요약을 만들어 `phase = .finished(summary)`로 바꿉니다.
    /// 일시정지 중에도 부를 수 있습니다.
    ///
    /// - 거리가 0보다 크면 워치에 기록하고 iPhone으로 보냅니다. iPhone이 없으면 갖고 있다가 연결되면 보냅니다.
    /// - 거리가 0이면 요약은 보여주되(페이스 "--’--”") 기록·동기화는 하지 않습니다.
    /// - 건강 앱 저장에 실패해도 마지막 실시간 값으로 요약을 만들어 로컬에는 남기고, `failure = .saveFailed`를 띄웁니다.
    func end() async {
        guard isActive, !isEnding, !isStarting else { return }
        isEnding = true

        let endedAt = Date()
        let liveElapsed = provider.elapsedTime(at: endedAt)
        let result: WorkoutResult
        do {
            result = try await provider.end()
        } catch {
            if failure == nil { failure = Self.workoutError(from: error, fallback: WorkoutError.saveFailed) }
            result = WorkoutResult(
                distanceMeters: distanceMeters,
                duration: liveElapsed,
                startedAt: endedAt.addingTimeInterval(-liveElapsed),
                finishedAt: endedAt,
                averageHeartRate: nil
            )
        }

        // 종료 직전에 들어온 마지막 샘플까지 반영합니다. 거리는 줄어들지 않습니다.
        if result.distanceMeters.isFinite, result.distanceMeters > distanceMeters {
            distanceMeters = result.distanceMeters
            enqueueNewArrivals()
        }
        let summary = RunSummary(
            id: linkRunID.uuidString,
            distanceMeters: distanceMeters,
            // 러닝 시계와 같은 값이 보이도록 반올림하지 않고 버립니다.
            durationSeconds: result.duration.isFinite ? Int(max(result.duration, 0)) : 0,
            startedAt: result.startedAt,
            finishedAt: result.finishedAt,
            averageHeartRate: result.averageHeartRate
        )
        if summary.isRecordable { store.add(summary) }

        phase = .finished(summary)
        isEnding = false
        isPrepared = false
        haptics.play(.end)

        sendPendingRuns()
    }

    /// 현재 `pendingArrival`을 다 보여줬음을 알립니다. 대기 중인 다음 도착이 있으면 이어서 나옵니다.
    func acknowledgeArrival() {
        guard !arrivalQueue.isEmpty else { return }
        arrivalQueue.removeFirst()
        if !arrivalQueue.isEmpty { haptics.play(.checkpointArrival) }
    }

    /// `failure` 안내를 닫습니다.
    func dismissFailure() {
        failure = nil
    }

    /// 요약 화면의 "완료" 또는 카운트다운 취소 시 `.idle`로 되돌립니다.
    /// 아직 보여주지 못한 도착 축하는 사라지며, 측정 중에는 아무 일도 하지 않습니다(먼저 `end()`).
    func reset() {
        guard !isActive, !isStarting, !isEnding else { return }
        generation += 1
        if isPrepared {
            // 카운트다운 중에 그만뒀다면 iPhone 화면도 닫히도록 알립니다.
            if hasAnnouncedToCompanion { sendStatus(.ended) }
            provider.discard()
        }
        isPrepared = false
        phase = .idle
        failure = nil
        clearLiveValues()
        updateBase()
    }

    /// `date` 시점의 운동 경과 시간(초). `TimelineView`의 `context.date`를 넘겨 시계를 그립니다.
    /// 일시정지 구간은 빠지고, 앱이 백그라운드에 있었어도 정확합니다. 종료 후에는 요약의 시간으로 고정됩니다.
    func elapsedTime(at date: Date) -> TimeInterval {
        switch phase {
        case .idle: return 0
        case .running, .paused: return provider.elapsedTime(at: date)
        case .finished(let summary): return TimeInterval(summary.durationSeconds)
        }
    }

    // MARK: 측정기 이벤트 (항상 메인 액터)

    private func handle(_ event: WorkoutEvent) {
        switch event {
        case .stateChanged(.running):
            if phase == .paused {
                phase = .running
                haptics.play(.resume)
                sendStatus(.running)
            } else if isStarting {
                beginRunningIfNeeded()
            }
        case .stateChanged(.paused):
            guard phase == .running else { return }
            phase = .paused
            haptics.play(.pause)
            sendStatus(.paused)
        case .stateChanged(.stopped):
            // 시스템이 세션을 끝냈습니다. 지금까지의 기록으로 마무리합니다.
            guard isActive, !isStarting, !isEnding else { return }
            Task { await end() }
        case .distance(let meters):
            guard isActive || isStarting, meters.isFinite, meters > distanceMeters else { return }
            distanceMeters = meters
            enqueueNewArrivals()
            sendLiveStatus()
        case .heartRate(let bpm):
            guard isActive || isStarting, bpm.isFinite, bpm > 0 else { return }
            heartRate = bpm
            sendLiveStatus()
        case .failed(let error):
            // 측정 도중 실패: 이유를 띄우고, 지금까지의 기록은 살려서 마무리합니다.
            guard isActive, !isStarting, !isEnding else { return }
            failure = error
            Task { await end() }
        case .companionData(let data):
            handleCompanionMessage(data)
        }
    }

    // MARK: 여정 거리

    /// 워치 앱이 화면에 나올 때마다 부릅니다. iPhone과 연결할 준비가 끝나지 않았다면 다시 시도하고,
    /// 아직 iPhone에 더해지지 않은 러닝이 있으면 다시 보냅니다.
    func reconnectToPhone() {
        sync.activate()
        sendPendingRuns()
    }

    /// iPhone이 기록에 넣었다고 알려 올 때까지 갖고 있는 러닝을 보냅니다. 여러 번 보내도 iPhone에는 한 번만 더해집니다.
    private func sendPendingRuns() {
        sync.send(store.progress.pendingRuns)
    }

    /// iPhone이 알려 준 핀한 방의 거리를 반영합니다.
    /// iPhone도 러닝을 시작할 때의 거리를 끝까지 쓰므로, 달리는 중이거나 기록 화면이 떠 있으면 저장만 하고 다음 러닝부터 씁니다.
    private func receive(_ journey: WatchJourney) {
        store.receive(journey)
        sendPendingRuns()
        guard phase == .idle, !isStarting else { return }
        updateBase()
    }

    private func updateBase() {
        base = store.progress
        announcedIndex = JourneyRoute.currentIndex(atTotalMeters: base.meters)
    }

    // MARK: iPhone 앱과 주고받기

    /// iPhone 화면에서 누른 버튼을 워치의 같은 버튼을 누른 것처럼 처리합니다.
    private func handleCompanionMessage(_ data: Data) {
        guard case .command(let command) = RunLinkCodec.decode(data) else { return }
        switch command {
        case .pause: pause()
        case .resume: resume()
        case .end: Task { await end() }
        }
    }

    /// 거리·심박이 바뀔 때마다 지금 상태를 보냅니다. (측정값은 몇 초에 한 번꼴로 들어옵니다.)
    private func sendLiveStatus() {
        switch phase {
        case .running: sendStatus(.running)
        case .paused: sendStatus(.paused)
        case .idle, .finished: break
        }
    }

    private func sendStatus(_ linkPhase: RunLinkStatus.Phase, countdownRemaining: TimeInterval? = nil) {
        let status = makeStatus(
            linkPhase,
            countdownRemaining: countdownRemaining,
            elapsed: provider.elapsedTime(at: Date()),
            distanceMeters: distanceMeters
        )
        guard let data = RunLinkCodec.encode(.status(status)) else { return }
        hasAnnouncedToCompanion = true
        provider.sendToCompanion(data)
    }

    /// 러닝이 끝났을 때 iPhone 앱에 보낼 마지막 메시지. 요약 화면과 같은 값(거리는 큰 쪽, 시간은 초 단위로 버림)을 담습니다.
    private func finalStatusData(for result: WorkoutResult) -> Data? {
        let distance = result.distanceMeters.isFinite ? max(result.distanceMeters, distanceMeters) : distanceMeters
        let duration = result.duration.isFinite ? Double(Int(max(result.duration, 0))) : 0
        return RunLinkCodec.encode(.status(makeStatus(.ended, elapsed: duration, distanceMeters: distance)))
    }

    private func makeStatus(
        _ linkPhase: RunLinkStatus.Phase,
        countdownRemaining: TimeInterval? = nil,
        elapsed: TimeInterval,
        distanceMeters: Double
    ) -> RunLinkStatus {
        linkSequence += 1
        return RunLinkStatus(
            runID: linkRunID,
            phase: linkPhase,
            countdownRemaining: countdownRemaining,
            elapsed: elapsed,
            distanceMeters: distanceMeters,
            heartRate: heartRate,
            sequence: linkSequence
        )
    }

    private func beginRunningIfNeeded() {
        guard phase == .idle else { return }
        phase = .running
        haptics.play(.start)
        sendStatus(.running)
    }

    /// 누적 거리가 새로 넘은 체크포인트를 모두 대기열에 넣습니다.
    private func enqueueNewArrivals() {
        let reached = JourneyRoute.checkpointsReached(afterIndex: announcedIndex, atTotalMeters: journeyMeters)
        guard !reached.isEmpty else { return }
        announcedIndex += reached.count
        let wasEmpty = arrivalQueue.isEmpty
        arrivalQueue.append(contentsOf: reached)
        if wasEmpty { haptics.play(.checkpointArrival) }
    }

    private func clearLiveValues() {
        distanceMeters = 0
        heartRate = nil
        arrivalQueue = []
    }

    private static func workoutError(
        from error: any Error,
        fallback: (String) -> WorkoutError = WorkoutError.sessionFailed
    ) -> WorkoutError {
        (error as? WorkoutError) ?? fallback(error.localizedDescription)
    }
}

// MARK: - 조립

extension RunSession {
    /// 앱에서 쓰는 실제 구성입니다. 앱 시작 시 한 번만 만들어 환경에 넣으세요.
    /// (`@State private var session = RunSession.live()` → `.environment(session)`)
    ///
    /// 기본은 HealthKit 측정 + UserDefaults 저장 + iPhone에서 핀한 방의 거리 받기.
    /// `-RunMateDemoWorkout` 인자가 있으면 빠른 가짜 측정기를, `-RunMateResetJourney`가 있으면 저장된 여정을 지우고 0km에서 시작합니다(iPhone의 거리도 받지 않음).
    static func live(options: LaunchOptions = .current, defaults: UserDefaults = .standard) -> RunSession {
        let store = UserDefaultsJourneyProgressStore(defaults: defaults)
        if options.resetsJourney { store.reset() }

        let provider: any WorkoutProvider
        let haptics: any RunHaptics
        #if os(watchOS)
        provider = options.usesDemoWorkout
            ? SimulatedWorkoutProvider(speedMultiplier: LaunchOptions.demoSpeedMultiplier)
            : HealthKitWorkoutProvider()
        haptics = WatchRunHaptics()
        #else
        provider = SimulatedWorkoutProvider(
            speedMultiplier: options.usesDemoWorkout ? LaunchOptions.demoSpeedMultiplier : 1
        )
        haptics = SilentRunHaptics()
        #endif

        let sync: any RunSyncing = options.resetsJourney ? LocalOnlyRunSync() : PhoneRunSync()
        return RunSession(provider: provider, store: store, sync: sync, haptics: haptics)
    }

    /// 프리뷰에서 고를 수 있는 화면 상태.
    enum PreviewPhase: Sendable {
        case idle, running, paused, finished
    }

    /// SwiftUI 프리뷰용 세션입니다. 디스크·HealthKit·햅틱을 쓰지 않습니다.
    ///
    /// `.running`이면 가짜 측정기가 실제로 돌아 시계·거리·심박이 움직입니다(6'00"/km).
    /// `baseJourneyMeters + distanceMeters`가 체크포인트를 넘도록 주면 `pendingArrival`이 채워진 상태가 됩니다.
    /// 예: `RunSession.preview(phase: .running, baseJourneyMeters: 8_000, distanceMeters: 5_280)` → "수원 도착!"
    static func preview(
        phase: PreviewPhase = .idle,
        baseJourneyMeters: Double = 3_000,
        distanceMeters: Double = 5_280,
        failure: WorkoutError? = nil
    ) -> RunSession {
        let pace: Double = 360
        let provider = SimulatedWorkoutProvider(paceSecondsPerKilometer: pace)
        let store = InMemoryJourneyProgressStore(journeyDistanceMeters: baseJourneyMeters)
        let session = RunSession(provider: provider, store: store)
        session.failure = failure
        guard phase != .idle else { return session }

        let elapsed = distanceMeters / 1_000 * pace
        session.distanceMeters = distanceMeters
        session.heartRate = provider.heartRate(at: elapsed)
        session.enqueueNewArrivals()

        switch phase {
        case .idle:
            break
        case .running:
            provider.begin(elapsed: elapsed, paused: false)
            session.phase = .running
        case .paused:
            provider.begin(elapsed: elapsed, paused: true)
            session.phase = .paused
        case .finished:
            let now = Date()
            session.phase = .finished(RunSummary(
                distanceMeters: distanceMeters,
                durationSeconds: Int(elapsed),
                startedAt: now.addingTimeInterval(-elapsed),
                finishedAt: now,
                averageHeartRate: 148
            ))
        }
        return session
    }
}
