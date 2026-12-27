import Foundation
import Observation

/// 러닝 한 번의 진행 상태입니다. 러닝 화면들은 이것만 보고 그립니다.
///
/// 누가 재는지는 두 가지입니다.
/// - iPhone: GPS로 직접 잽니다(`RunDistanceTracking`).
/// - 워치: 워치가 재고, iPhone은 워치가 보내는 상태(`RunLinkStatus`)를 그대로 보여 줍니다.
///
/// iPhone에서 시작하면 먼저 워치를 깨워 보고, 워치가 받으면 워치가 재고 아니면 iPhone이 잽니다.
/// 워치에서 먼저 시작한 러닝은 처음부터 워치가 잽니다.
@MainActor
@Observable
final class RunSession: Identifiable {
    enum Phase: Equatable {
        /// 권한을 확인하고 워치를 깨우는 중. 금방 지나갑니다.
        case preparing
        /// 3·2·1. `endsAt`에 러닝이 시작됩니다.
        case countdown(endsAt: Date)
        case running
        case paused
        case finished(RunResult)
    }

    enum Failure: Equatable {
        /// 위치 권한이 없고 워치도 없어 거리를 잴 방법이 없습니다.
        case cannotMeasure
    }

    /// 기다리는 시간들. 테스트에서 줄여 쓸 수 있게 묶어 두었습니다.
    struct Timing {
        /// 카운트다운 길이(초).
        var countdown: TimeInterval = 3
        /// 워치를 깨운 뒤 워치의 첫 소식을 기다리는 시간(초). 넘기면 iPhone이 직접 잽니다.
        var watchWait: TimeInterval = 10
        /// 워치에 종료를 부탁하고 최종 값을 기다리는 시간(초). 넘기면 지금 값으로 끝냅니다.
        /// 워치가 운동을 건강 앱에 저장하고 답하기까지 몇 초 걸릴 수 있습니다.
        var watchEndWait: TimeInterval = 6
        /// 워치의 운동 세션이 끝났다는 신호를 받은 뒤 마지막 상태 메시지를 기다리는 시간(초).
        var remoteEndGrace: TimeInterval = 1.5
    }

    /// 카운트다운이 시작하는 숫자.
    static let countdownSeconds: TimeInterval = Timing().countdown

    nonisolated let id: UUID
    let journey: RunJourney

    private(set) var phase: Phase = .preparing
    private(set) var distanceMeters: Double = 0
    /// 지금 있는 도시. 체크포인트에 도착하면 바뀝니다. 거리가 늘 때마다 화면 전체를 다시 그리지 않게 따로 둡니다.
    private(set) var place: JourneyLocation
    /// 분당 심박수. 워치가 잴 때만 값이 있습니다.
    private(set) var heartRate: Double? {
        didSet {
            guard let heartRate, heartRate > 0, phase == .running else { return }
            heartRateSum += heartRate
            heartRateCount += 1
        }
    }
    /// 방금 도착해서 축하 화면을 띄워야 하는 체크포인트. 확인을 누르면 `nil`이 됩니다.
    private(set) var arrivedCheckpointName: String?
    private(set) var failure: Failure?
    /// 종료 버튼을 누른 뒤 마무리하는 중.
    private(set) var isEnding = false
    /// 앱이 꺼져서 끊긴 시각. 되살린 러닝을 다시 이어 달리기 전까지만 값이 있습니다.
    private(set) var interruptedAt: Date?
    /// 되살린 러닝을 어떻게 할지 물어봐야 하는지.
    private(set) var asksToResume = false

    /// iPhone에서 시작했을 때, 잴 수 있는지 확인한 뒤 카운트다운 전에 부르고 끝날 때까지 기다립니다. 달리는 중에 권한 창이 뜨지 않게 합니다.
    @ObservationIgnored var beforeCountdown: (@MainActor () async -> Void)?
    /// 러닝이 끝났을 때 한 번 불립니다.
    @ObservationIgnored var onFinish: ((RunResult) -> Void)?
    @ObservationIgnored var onCheckpointReached: ((String) -> Void)?
    /// 워치가 달리기 시작하기 전(카운트다운 중)에 그만뒀을 때 불립니다. 결과 없이 화면을 닫으면 됩니다.
    @ObservationIgnored var onCancel: (() -> Void)?
    /// 되살린 러닝을 이어 달리기 시작했을 때 불립니다.
    @ObservationIgnored var onContinue: (() -> Void)?

    private enum Measurer: Equatable {
        /// 아직 정해지지 않음(iPhone에서 시작해 준비·카운트다운 중).
        case undecided
        case phone
        case watch
    }

    @ObservationIgnored private let tracker: RunDistanceTracking
    @ObservationIgnored private let link: WatchRunLinking
    @ObservationIgnored private let timing: Timing
    @ObservationIgnored private var measurer: Measurer = .undecided
    @ObservationIgnored private var clock = RunClock()
    @ObservationIgnored private(set) var startedAt: Date?
    /// 평균 심박수를 구하려고 달리는 동안 받은 값을 모읍니다.
    @ObservationIgnored private var heartRateSum: Double = 0
    @ObservationIgnored private var heartRateCount = 0
    /// 체크포인트에 도착했는지 여기까지 확인했습니다(m).
    @ObservationIgnored private var checkedMeters: Double = 0
    /// 워치가 깨어났다고 답했는지.
    @ObservationIgnored private var watchLaunched = false
    /// 지금 따라가고 있는 워치 러닝의 번호.
    @ObservationIgnored private var watchRunID: UUID?
    @ObservationIgnored private var lastSequence = Int.min
    @ObservationIgnored private var countdownTask: Task<Void, Never>?
    @ObservationIgnored private var watchWaitTask: Task<Void, Never>?

    init(
        id: UUID = UUID(), journey: RunJourney, tracker: RunDistanceTracking, link: WatchRunLinking, timing: Timing = Timing()
    ) {
        self.id = id
        self.journey = journey
        place = journey.place(afterRunning: 0)
        self.tracker = tracker
        self.link = link
        self.timing = timing
        tracker.onDistance = { [weak self] meters in
            guard let self, self.measurer == .phone else { return }
            self.setDistance(meters)
        }
    }

    /// 앱이 꺼지기 전에 저장해 둔 러닝을 멈춘 상태로 되살립니다. iPhone이 재던 러닝만 저장하므로 이어서도 iPhone이 잽니다.
    convenience init(restoring snapshot: RunSnapshot, tracker: RunDistanceTracking, link: WatchRunLinking, timing: Timing = Timing()) {
        self.init(id: snapshot.id, journey: snapshot.journey, tracker: tracker, link: link, timing: timing)
        measurer = .phone
        startedAt = snapshot.startedAt
        interruptedAt = snapshot.savedAt
        asksToResume = true
        distanceMeters = snapshot.distanceMeters
        checkedMeters = snapshot.distanceMeters
        place = journey.place(afterRunning: snapshot.distanceMeters)
        clock.sync(elapsed: snapshot.elapsed, isRunning: false, at: .now)
        phase = .paused
    }

    /// 앱이 꺼질 때를 대비해 저장할 값. 워치가 재는 러닝은 워치에 남아 있으므로 저장하지 않습니다.
    func snapshot(at date: Date) -> RunSnapshot? {
        guard measurer == .phone, isActive, interruptedAt == nil, let startedAt else { return nil }
        return RunSnapshot(
            id: id, journey: journey, startedAt: startedAt, savedAt: date,
            distanceMeters: distanceMeters, elapsed: clock.elapsed(at: date)
        )
    }

    /// 달리는 중이거나 일시정지 상태인지(= 러닝 화면을 보여 줄 때인지).
    var isActive: Bool { phase == .running || phase == .paused }

    var isFinished: Bool {
        if case .finished = phase { return true }
        return false
    }

    /// 구간 진행률(0…1). 러닝 화면 맨 위 막대에 씁니다.
    var journeyProgress: Double { journey.progress(afterRunning: distanceMeters) }

    /// `date` 시점까지 흐른 러닝 시간(초). 일시정지한 시간은 빠져 있습니다.
    func elapsed(at date: Date) -> TimeInterval { clock.elapsed(at: date) }

    // MARK: - 시작

    /// iPhone의 시작 버튼으로 시작합니다. 권한 확인 → 워치 깨우기 → 카운트다운 → 측정 순서입니다.
    func begin() async {
        guard phase == .preparing, measurer == .undecided else { return }
        // 워치 깨우기와 위치 권한 확인을 동시에 진행합니다.
        let link = link
        let launch = Task { await link.requestWatchStart() }
        let canMeasure = await tracker.prepare()
        watchLaunched = await launch.value
        // 기다리는 동안 워치의 첫 소식이 와서 이미 다음 단계로 넘어갔다면 그대로 둡니다.
        guard phase == .preparing else { return }
        guard canMeasure || watchLaunched || measurer == .watch else {
            failure = .cannotMeasure
            return
        }
        await beforeCountdown?()
        guard phase == .preparing else { return }
        startCountdown(seconds: timing.countdown)
    }

    private func startCountdown(seconds: TimeInterval) {
        let endsAt = Date.now.addingTimeInterval(max(seconds, 0))
        phase = .countdown(endsAt: endsAt)
        countdownTask?.cancel()
        countdownTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(seconds, 0)))
            guard !Task.isCancelled else { return }
            self?.countdownDidEnd()
        }
    }

    private func countdownDidEnd() {
        guard case .countdown = phase else { return }
        if measurer == .watch || watchLaunched {
            // 워치가 잽니다. 워치가 "달리는 중"이라고 알려 줄 때까지 시계는 0에서 기다립니다.
            measurer = .watch
            phase = .running
            waitForWatch()
        } else {
            startPhoneMeasuring()
        }
    }

    private func startPhoneMeasuring() {
        measurer = .phone
        let now = Date.now
        startedAt = now
        clock.start(at: now)
        tracker.start(from: 0)
        phase = .running
    }

    /// 워치의 소식이 끝내 오지 않으면 iPhone이 대신 잽니다.
    private func waitForWatch() {
        watchWaitTask?.cancel()
        watchWaitTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(self?.timing.watchWait ?? 0))
            guard !Task.isCancelled, let self else { return }
            guard self.measurer == .watch, self.watchRunID == nil, self.isActive else { return }
            if await self.tracker.prepare() {
                guard self.measurer == .watch, self.watchRunID == nil, self.isActive else { return }
                let wasPaused = self.phase == .paused
                self.startPhoneMeasuring()
                if wasPaused { self.pause() }
            } else {
                self.failure = .cannotMeasure
            }
        }
    }

    // MARK: - 워치가 보낸 상태

    /// 이 상태 메시지가 이 러닝의 것인지. 아니면 새 러닝이 시작된 것일 수 있습니다.
    func accepts(_ status: RunLinkStatus) -> Bool {
        if let watchRunID { return status.runID == watchRunID }
        switch measurer {
        case .undecided, .watch: return !isFinished
        case .phone: return false
        }
    }

    /// 워치가 보낸 상태를 반영합니다.
    func apply(_ status: RunLinkStatus) {
        guard accepts(status), !isFinished else { return }
        // 순서가 뒤바뀌어 늦게 온 옛 메시지는 버립니다.
        guard status.sequence > lastSequence else { return }
        lastSequence = status.sequence
        measurer = .watch
        watchRunID = status.runID
        watchWaitTask?.cancel()
        heartRate = status.heartRate

        let now = Date.now
        switch status.phase {
        case .countdown:
            // iPhone에서 시작했다면 이미 자기 카운트다운을 보여 주는 중이라 그대로 둡니다.
            // 워치에서 시작한 러닝만 워치의 남은 시간에 맞춥니다.
            if phase == .preparing {
                startCountdown(seconds: status.countdownRemaining ?? timing.countdown)
            }
        case .running:
            countdownTask?.cancel()
            if startedAt == nil { startedAt = now.addingTimeInterval(-status.elapsed) }
            clock.sync(elapsed: status.elapsed, isRunning: true, at: now)
            phase = .running
            setDistance(status.distanceMeters)
        case .paused:
            countdownTask?.cancel()
            if startedAt == nil { startedAt = now.addingTimeInterval(-status.elapsed) }
            clock.sync(elapsed: status.elapsed, isRunning: false, at: now)
            phase = .paused
            setDistance(status.distanceMeters)
        case .ended:
            // 한 번도 달리지 않고 끝났다면 워치에서 카운트다운 중에 그만둔 것입니다.
            guard startedAt != nil else {
                cancelByWatch()
                return
            }
            setDistance(status.distanceMeters)
            finish(duration: status.elapsed, hasFinalValues: true)
        }
    }

    /// 워치가 따로 보내 온 최종 기록으로 끝냅니다. 이 러닝의 기록이 아니거나 이미 끝났으면 아무 일도 하지 않습니다.
    func finish(with summary: RunSummary) {
        guard let watchRunID, watchRunID.uuidString == summary.id, !isFinished else { return }
        startedAt = summary.startedAt
        setDistance(max(summary.distanceMeters, distanceMeters))
        finish(duration: TimeInterval(summary.durationSeconds), at: summary.finishedAt, hasFinalValues: true)
    }

    /// 워치의 운동 세션이 끝났다는 시스템 신호. 보통은 그 전에 `ended` 상태가 먼저 옵니다.
    func remoteDidEnd() {
        guard measurer == .watch, !isFinished else { return }
        guard startedAt != nil else {
            cancelByWatch()
            return
        }
        Task { [weak self] in
            // 최종 값이 담긴 마지막 상태 메시지가 조금 늦게 올 수 있어 잠깐 기다립니다.
            try? await Task.sleep(for: .seconds(self?.timing.remoteEndGrace ?? 0))
            guard let self, !self.isFinished else { return }
            self.finish(duration: self.clock.elapsed(at: .now))
        }
    }

    // MARK: - 버튼

    func pause() {
        guard phase == .running else { return }
        if measurer == .watch { link.send(.pause) } else { tracker.pause() }
        clock.pause(at: .now)
        phase = .paused
    }

    func resume() {
        guard phase == .paused else { return }
        guard interruptedAt == nil else {
            asksToResume = false
            Task { await continueInterruptedRun() }
            return
        }
        if measurer == .watch {
            link.send(.resume)
            // 워치가 아직 달리기 시작 전이면(첫 소식을 기다리는 중) 시계는 0에 둡니다.
            if watchRunID != nil { clock.start(at: .now) }
        } else {
            tracker.resume()
            clock.start(at: .now)
        }
        phase = .running
    }

    /// 되살린 러닝을 저장된 거리부터 다시 잽니다. 앱이 꺼져 있던 동안의 거리와 시간은 더하지 않습니다.
    private func continueInterruptedRun() async {
        // 위치 권한을 "한 번 허용"으로 골랐다면 앱이 꺼질 때 풀리므로 다시 확인합니다.
        let canMeasure = await tracker.prepare()
        guard interruptedAt != nil, phase == .paused else { return }
        guard canMeasure else {
            failure = .cannotMeasure
            return
        }
        interruptedAt = nil
        tracker.start(from: distanceMeters)
        clock.start(at: .now)
        phase = .running
        onContinue?()
    }

    /// 되살린 러닝을 이어 달리지 않고 끊긴 데까지만 남깁니다.
    func finishInterruptedRun() {
        guard interruptedAt != nil else { return }
        asksToResume = false
        finish(duration: clock.elapsed(at: .now))
    }

    /// 권한이 없다는 안내를 닫습니다. 되살린 러닝은 기록이 남아 있으므로 화면을 닫지 않습니다.
    func dismissFailure() {
        failure = nil
    }

    func end() async {
        guard isActive, !isEnding else { return }
        isEnding = true
        defer { isEnding = false }
        if measurer == .watch, watchRunID != nil {
            // 워치가 운동을 마무리하고 최종 값을 보내 줍니다. 워치가 멀리 있어 답이 없으면 지금 값으로 끝냅니다.
            link.send(.end)
            let deadline = Date.now.addingTimeInterval(timing.watchEndWait)
            while !isFinished, Date.now < deadline {
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        finish(duration: clock.elapsed(at: .now))
    }

    /// 도착 축하 화면에서 확인을 눌렀을 때.
    func acknowledgeArrival() {
        arrivedCheckpointName = nil
    }

    /// 화면을 닫을 때 남은 작업을 정리합니다.
    func cancel() {
        countdownTask?.cancel()
        watchWaitTask?.cancel()
        tracker.stop()
    }

    // MARK: - 내부

    private func cancelByWatch() {
        cancel()
        onCancel?()
    }

    private func setDistance(_ meters: Double) {
        distanceMeters = max(meters, 0)
        guard distanceMeters > checkedMeters else { return }
        let arrivals = journey.checkpoints(from: checkedMeters, to: distanceMeters)
        checkedMeters = distanceMeters
        guard let latest = arrivals.last else { return }
        place = journey.place(afterRunning: distanceMeters)
        // 축하 화면을 닫지 않은 채 다음 도시에 도착했다면 가장 최근 도시를 보여 줍니다.
        arrivedCheckpointName = latest
        arrivals.forEach { onCheckpointReached?($0) }
    }

    /// - Parameters:
    ///   - date: 끝난 시각. 정하지 않으면 지금(되살린 러닝은 끊긴 시각)입니다.
    ///   - hasFinalValues: 워치가 보낸 최종 값으로 끝내는지.
    private func finish(duration: TimeInterval, at date: Date? = nil, hasFinalValues: Bool = false) {
        guard !isFinished else { return }
        let now = date ?? interruptedAt ?? .now
        countdownTask?.cancel()
        watchWaitTask?.cancel()
        tracker.stop()
        clock.pause(at: now)
        let duration = max(duration, 0)
        let result = RunResult(
            distanceMeters: distanceMeters,
            duration: duration,
            startedAt: startedAt ?? now.addingTimeInterval(-duration),
            finishedAt: now,
            passedCheckpointName: journey.checkpoints(from: 0, to: distanceMeters).last,
            source: measurer == .watch ? .watch : .phone,
            averageHeartRate: heartRateCount > 0 ? heartRateSum / Double(heartRateCount) : nil,
            watchRunID: measurer == .watch ? watchRunID : nil,
            awaitsWatch: measurer == .watch && watchRunID != nil && !hasFinalValues
        )
        // 도착 화면이 떠 있던 채로 끝났다면 결과 화면이 가려지지 않게 내립니다. (결과 화면이 같은 소식을 전합니다.)
        arrivedCheckpointName = nil
        phase = .finished(result)
        onFinish?(result)
    }
}

/// 일시정지를 뺀 러닝 시간을 재는 시계. 타이머를 돌리지 않고 시각만 기억해 두었다가 필요할 때 계산합니다.
struct RunClock {
    /// 마지막으로 멈췄을 때까지 쌓인 시간(초).
    private var accumulated: TimeInterval = 0
    /// 지금 흐르는 중이라면 흐르기 시작한 시각.
    private var runningSince: Date?

    func elapsed(at date: Date) -> TimeInterval {
        guard let runningSince else { return accumulated }
        return accumulated + max(date.timeIntervalSince(runningSince), 0)
    }

    mutating func start(at date: Date) {
        guard runningSince == nil else { return }
        runningSince = date
    }

    mutating func pause(at date: Date) {
        accumulated = elapsed(at: date)
        runningSince = nil
    }

    /// 워치가 알려 준 값으로 맞춥니다.
    mutating func sync(elapsed: TimeInterval, isRunning: Bool, at date: Date) {
        accumulated = max(elapsed, 0)
        runningSince = isRunning ? date : nil
    }
}

// MARK: - 미리보기용
// (`#Preview`는 릴리스 빌드에서도 컴파일되므로 `#if DEBUG`로 감싸지 않습니다.)

extension RunSession {
    /// 미리보기와 화면 확인용. 원하는 장면에서 멈춰 있는 러닝을 만듭니다.
    static func preview(
        _ phase: Phase,
        journey: RunJourney = .preview,
        distanceMeters: Double = 7_250,
        elapsed: TimeInterval = 42 * 60 + 3.11,
        arrived: Bool = false
    ) -> RunSession {
        let session = RunSession(journey: journey, tracker: SimulatedRunTracker(), link: NoWatchRunLink())
        session.measurer = .phone
        session.distanceMeters = distanceMeters
        session.clock.sync(elapsed: elapsed, isRunning: phase == .running, at: .now)
        session.phase = phase
        if arrived {
            session.place = .suwon
            session.arrivedCheckpointName = JourneyLocation.suwon.name
        }
        return session
    }
}

extension RunJourney {
    static let preview = RunJourney(roomID: "preview", startMeters: 2_000)
}

extension RunResult {
    static let preview = RunResult(
        distanceMeters: 13_460,
        duration: 42 * 60 + 3,
        startedAt: .now.addingTimeInterval(-42 * 60 - 3),
        finishedAt: .now,
        passedCheckpointName: "수원",
        source: .phone
    )
}
