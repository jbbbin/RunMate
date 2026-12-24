import Foundation
import Observation

/// 앱 전체에서 "지금 진행 중인 러닝"을 하나 들고 있습니다.
///
/// 러닝은 두 군데서 시작됩니다.
/// - iPhone의 시작 버튼: `start(journey:)`
/// - 워치의 시작 버튼: 워치가 보낸 첫 상태 메시지를 받으면 여기서 러닝을 만들어 화면을 띄웁니다.
///
/// `activeRun`이 생기면 `ContentView`가 러닝 화면을 전체 화면으로 덮습니다.
@MainActor
@Observable
final class RunCoordinator {
    fileprivate(set) var activeRun: RunSession?

    /// 러닝의 시작·끝을 기록하는 곳. 미리보기에서는 아무 일도 하지 않습니다.
    @ObservationIgnored var records: RunRecordSyncing = NoRunRecordSync()
    @ObservationIgnored private var onCheckpointReached: ((String, UUID) -> Void)?

    @ObservationIgnored private let link: WatchRunLinking
    @ObservationIgnored private let makeTracker: @MainActor () -> RunDistanceTracking
    @ObservationIgnored private let currentJourney: @MainActor () -> RunJourney?
    @ObservationIgnored private let timing: RunSession.Timing
    @ObservationIgnored private let progressInterval: Duration
    @ObservationIgnored private var progressTask: Task<Void, Never>?

    /// - Parameters:
    ///   - link: 워치와의 연결.
    ///   - makeTracker: iPhone이 직접 잴 때 쓸 측정기를 만드는 방법.
    ///   - currentJourney: 워치에서 먼저 시작했을 때 어떤 여정으로 달리는지(지금 핀한 방).
    ///   - timing: 카운트다운·대기 시간. 테스트에서만 바꿉니다.
    ///   - progressInterval: 친구들에게 지금 거리를 알리는 간격. 짧을수록 서버 사용량이 늘어납니다.
    init(
        link: WatchRunLinking,
        makeTracker: @escaping @MainActor () -> RunDistanceTracking,
        currentJourney: @escaping @MainActor () -> RunJourney?,
        timing: RunSession.Timing = RunSession.Timing(),
        progressInterval: Duration = .seconds(30)
    ) {
        self.progressInterval = progressInterval
        self.link = link
        self.timing = timing
        self.makeTracker = makeTracker
        self.currentJourney = currentJourney
        link.onStatus = { [weak self] status in self?.receive(status) }
        link.onRemoteEnd = { [weak self] in self?.activeRun?.remoteDidEnd() }
        // 워치가 먼저 시작하면 시스템이 이 앱을 백그라운드에서 깨우므로, 앱이 켜지자마자 받을 준비를 합니다.
        link.activate()
    }

    /// iPhone의 시작 버튼을 눌렀을 때.
    func start(journey: RunJourney) {
        guard activeRun == nil else { return }
        let run = makeRun(journey: journey)
        activeRun = run
        Task { await run.begin() }
    }

    /// 결과 화면을 닫거나, 시작에 실패해 돌아갈 때.
    func close() {
        guard let run = activeRun else { return }
        run.cancel()
        activeRun = nil
        if !run.isFinished { records.runDidCancel() }
    }

    private func makeRun(journey: RunJourney) -> RunSession {
        let run = RunSession(journey: journey, tracker: makeTracker(), link: link, timing: timing)
        let runID = run.id
        run.onCheckpointReached = { [weak self] name in self?.onCheckpointReached?(name, runID) }
        run.onFinish = { [weak self] result in
            self?.records.runDidFinish(result, id: runID)
        }
        run.onCancel = { [weak self, weak run] in
            guard let self, self.activeRun === run else { return }
            self.close()
        }
        records.runDidStart()
        reportProgress(of: run)
        return run
    }

    /// 친구들이 지금 거리를 볼 수 있게 달리는 동안 주기적으로 알립니다.
    private func reportProgress(of run: RunSession) {
        progressTask?.cancel()
        progressTask = Task { [weak self, weak run] in
            while true {
                try? await Task.sleep(for: self?.progressInterval ?? .zero)
                guard !Task.isCancelled, let self, let run, self.activeRun === run, !run.isFinished else { return }
                self.records.runDidUpdate(distanceMeters: run.distanceMeters)
            }
        }
    }

    private func receive(_ status: RunLinkStatus) {
        if let run = activeRun, run.accepts(status) {
            run.apply(status)
            return
        }
        // iPhone이 직접 재는 러닝이 진행 중이면, 뒤늦게 온 워치 소식은 따르지 않습니다.
        // (이 경우 워치는 자기 러닝을 따로 기록하고 있으므로 워치에서 직접 끝내야 합니다.)
        if let run = activeRun, !run.isFinished { return }
        // 워치에서 새 러닝이 시작됐습니다. 이미 끝난 러닝의 마지막 메시지라면 무시합니다.
        guard status.phase != .ended else { return }
        activeRun?.cancel()
        let run = makeRun(journey: currentJourney() ?? .unpinned)
        activeRun = run
        run.apply(status)
    }
}

extension RunCoordinator {
    /// 실제 앱에서 쓰는 구성. 핀한 방의 여정으로 달립니다.
    static func live(rooms: RoomStore, records: RunRecordSyncing) -> RunCoordinator {
        let currentJourney: @MainActor () -> RunJourney? = { rooms.pinnedRoom.map(RunJourney.init(room:)) }
        #if DEBUG
        if let debug = RunDebugLaunch.coordinator(currentJourney: currentJourney) {
            debug.records = records
            return debug
        }
        #endif
        let coordinator = RunCoordinator(
            link: HealthKitWatchRunLink(),
            makeTracker: { LocationRunTracker() },
            currentJourney: currentJourney
        )
        coordinator.records = records
        coordinator.onCheckpointReached = { name, runID in
            Task { await ProfileNotifications.postMilestone(name, runID: runID) }
        }
        return coordinator
    }
}

extension RunCoordinator {
    /// 미리보기용. 워치와 연결하지 않고 가짜 측정기로 달립니다.
    static func preview(rooms: RoomStore) -> RunCoordinator {
        RunCoordinator(
            link: NoWatchRunLink(),
            makeTracker: { SimulatedRunTracker() },
            currentJourney: { rooms.pinnedRoom.map(RunJourney.init(room:)) }
        )
    }
}

/// 러닝의 시작과 끝을 받아 기록하는 자리입니다. 실제 구현은 `RunRecorder`입니다.
@MainActor
protocol RunRecordSyncing {
    func runDidStart()
    /// 달리는 동안 일정한 간격으로 부릅니다.
    func runDidUpdate(distanceMeters: Double)
    /// - Parameter id: 러닝 한 번의 번호. 같은 러닝을 두 번 저장하지 않게 합니다.
    func runDidFinish(_ result: RunResult, id: UUID)
    /// 결과 없이 그만뒀을 때(카운트다운 중 취소, 권한 없음 등).
    func runDidCancel()
}

struct NoRunRecordSync: RunRecordSyncing {
    func runDidStart() {}
    func runDidUpdate(distanceMeters: Double) {}
    func runDidFinish(_ result: RunResult, id: UUID) {}
    func runDidCancel() {}
}

#if DEBUG
/// 개발용 실행 옵션. Xcode 스킴의 "Arguments Passed On Launch"에 넣어 씁니다.
///
/// - `-RunMateDemoRun`: GPS 대신 가짜 측정기로 달립니다(워치 연결 없음). 시뮬레이터에서 흐름을 볼 때 씁니다.
/// - `-RunMateDemoSpeed <배수>`: 가짜 측정기의 속도 배수. 예: `200`이면 금방 체크포인트에 도착합니다.
/// - `-RunMateRunScreen <countdown|running|paused|checkpoint|result>`: 켜자마자 해당 러닝 화면을 멈춘 채로 띄웁니다.
/// - `-RunMateAutoStart`: 켜자마자 시작 버튼을 누른 것처럼 러닝을 시작합니다.
/// - `-RunMateAutoEnd <초>`: `-RunMateAutoStart`와 함께 쓰면 그 시간 뒤에 러닝을 끝냅니다.
@MainActor
enum RunDebugLaunch {
    static func coordinator(currentJourney: @escaping @MainActor () -> RunJourney?) -> RunCoordinator? {
        let defaults = UserDefaults.standard
        let arguments = ProcessInfo.processInfo.arguments
        let screen = defaults.string(forKey: "RunMateRunScreen")
        let isDemo = arguments.contains("-RunMateDemoRun")
        let autoStarts = arguments.contains("-RunMateAutoStart")
        guard isDemo || autoStarts || screen != nil else { return nil }

        let coordinator: RunCoordinator
        if isDemo || screen != nil {
            let speed = max(defaults.double(forKey: "RunMateDemoSpeed"), 1)
            coordinator = RunCoordinator(
                link: NoWatchRunLink(),
                makeTracker: { SimulatedRunTracker(metersPerSecond: 2.8 * speed) },
                currentJourney: currentJourney
            )
        } else {
            coordinator = RunCoordinator(
                link: HealthKitWatchRunLink(),
                makeTracker: { LocationRunTracker() },
                currentJourney: currentJourney
            )
        }

        if let screen, let run = previewRun(screen, journey: currentJourney() ?? .preview) {
            coordinator.activeRun = run
        } else if autoStarts {
            let endAfter = defaults.double(forKey: "RunMateAutoEnd")
            Task {
                coordinator.start(journey: currentJourney() ?? .preview)
                guard endAfter > 0 else { return }
                try? await Task.sleep(for: .seconds(endAfter))
                await coordinator.activeRun?.end()
            }
        }
        return coordinator
    }

    private static func previewRun(_ screen: String, journey: RunJourney) -> RunSession? {
        switch screen {
        case "countdown": return .preview(.countdown(endsAt: .now.addingTimeInterval(3_600)), journey: journey)
        case "running": return .preview(.running, journey: journey)
        case "paused": return .preview(.paused, journey: journey)
        case "checkpoint": return .preview(.running, journey: journey, arrived: true)
        case "result": return .preview(.finished(.preview), journey: journey)
        default: return nil
        }
    }
}
#endif
