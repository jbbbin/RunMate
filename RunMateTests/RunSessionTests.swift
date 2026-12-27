import Foundation
import Testing
@testable import RunMate

/// 원하는 거리를 바로 넣을 수 있는 측정기.
@MainActor
private final class FakeTracker: RunDistanceTracking {
    var onDistance: ((Double) -> Void)?
    var canMeasure = true
    private(set) var startMeters: Double?

    func prepare() async -> Bool { canMeasure }
    func start(from meters: Double) { startMeters = meters }
    func pause() {}
    func resume() {}
    func stop() {}
}

@MainActor
private final class FakeRecords: RunRecordSyncing {
    private(set) var startDates: [Date] = []
    private(set) var results: [(result: RunResult, id: UUID)] = []
    private(set) var watchRuns: [RunSummary] = []

    func runDidStart(at date: Date) { startDates.append(date) }
    func runDidUpdate(distanceMeters: Double) {}
    func runDidFinish(_ result: RunResult, id: UUID) { results.append((result, id)) }
    func watchRunDidArrive(_ run: RunSummary) { watchRuns.append(run) }
    func runDidCancel() {}
}

@MainActor
private func wait(until condition: () -> Bool) async {
    for _ in 0..<500 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
}

struct RunJourneyTests {
    @Test func 도착하면_다음_구간으로_넘어간다() {
        let journey = RunJourney(roomID: "a", startMeters: 8_000)
        #expect(journey.place(afterRunning: 1_999) == .seoul)
        #expect(journey.place(afterRunning: 2_000) == .suwon)
        #expect(journey.progress(afterRunning: 1_000) == 0.9)
        #expect(journey.progress(afterRunning: 2_000) == 0)
        #expect(journey.progress(afterRunning: 2_000 + 7_500) == 0.5)
    }

    @Test func 지난_체크포인트를_빠짐없이_한_번씩만_찾는다() {
        let journey = RunJourney(roomID: "a", startMeters: 8_000)
        #expect(journey.checkpoints(from: 0, to: 1_999).isEmpty)
        #expect(journey.checkpoints(from: 1_999, to: 2_000) == ["수원"])
        #expect(journey.checkpoints(from: 2_000, to: 3_000).isEmpty)
        #expect(journey.checkpoints(from: 0, to: 17_000) == ["수원", "전주"])
    }

    @Test func 도시에서_출발하면_그_도시는_다시_축하하지_않는다() {
        #expect(RunJourney(roomID: "a", startMeters: 10_000).checkpoints(from: 0, to: 500).isEmpty)
        #expect(RunJourney(roomID: "a", startMeters: 0).checkpoints(from: 0, to: 500).isEmpty)
    }

    @Test func 완주는_한_번만_알린다() {
        #expect(RunJourney(roomID: "a", startMeters: 599_000).checkpoints(from: 0, to: 2_000) == ["완주"])
        #expect(RunJourney(roomID: "a", startMeters: 600_000).checkpoints(from: 0, to: 2_000).isEmpty)
        #expect(RunJourney(roomID: "a", startMeters: 610_000).progress(afterRunning: 0) == 1)
    }

    @Test func 방_없이_달리면_체크포인트가_없다() {
        #expect(RunJourney.unpinned.checkpoints(from: 0, to: 700_000).isEmpty)
        #expect(RunJourney.unpinned.place(afterRunning: 50_000) == .seoul)
        #expect(RunJourney.unpinned.progress(afterRunning: 50_000) == 0)
    }
}

@MainActor
struct RunSessionTests {
    private let journey = RunJourney(roomID: "a", startMeters: 8_000)
    private let file = RunSnapshotFile(url: .temporaryDirectory.appending(path: "RunMateTests-\(UUID().uuidString)/ActiveRun.json"))
    private let tracker = FakeTracker()
    private let records = FakeRecords()

    private func makeCoordinator() -> RunCoordinator {
        let tracker = tracker
        let coordinator = RunCoordinator(
            link: NoWatchRunLink(), makeTracker: { tracker }, currentJourney: { nil },
            timing: RunSession.Timing(countdown: 0), snapshotFile: file, snapshotInterval: .milliseconds(10)
        )
        coordinator.records = records
        return coordinator
    }

    private func snapshot(meters: Double = 3_000) -> RunSnapshot {
        RunSnapshot(
            id: UUID(), journey: journey, startedAt: Date(timeIntervalSince1970: 1_750_000_000),
            savedAt: Date(timeIntervalSince1970: 1_750_001_000), distanceMeters: meters, elapsed: 900
        )
    }

    @Test func 알림_허용을_고른_뒤에_카운트다운을_시작한다() async {
        let run = RunSession(journey: journey, tracker: tracker, link: NoWatchRunLink(), timing: .init(countdown: 0))
        var phases: [RunSession.Phase] = []
        run.beforeCountdown = { phases.append(run.phase) }
        await run.begin()
        #expect(phases == [.preparing])
        await wait { run.isActive }
        #expect(run.isActive)

        // 거리를 잴 수 없어 달리지 못할 때는 묻지 않습니다.
        tracker.canMeasure = false
        let failed = RunSession(journey: journey, tracker: tracker, link: NoWatchRunLink(), timing: .init(countdown: 0))
        failed.beforeCountdown = { phases.append(failed.phase) }
        await failed.begin()
        #expect(failed.failure == .cannotMeasure)
        #expect(phases.count == 1)
    }

    @Test func 한_번에_체크포인트를_두_곳_지나도_모두_알린다() async throws {
        let run = RunSession(journey: journey, tracker: tracker, link: NoWatchRunLink(), timing: .init(countdown: 0))
        var reached: [String] = []
        run.onCheckpointReached = { reached.append($0) }
        await run.begin()
        await wait { run.isActive }

        tracker.onDistance?(2_100)
        #expect(run.arrivedCheckpointName == "수원")
        #expect(run.place == .suwon)
        run.acknowledgeArrival()
        tracker.onDistance?(5_000)
        #expect(run.arrivedCheckpointName == nil)
        #expect(run.journeyProgress == 0.2)
        tracker.onDistance?(17_000)
        #expect(run.arrivedCheckpointName == "전주")
        #expect(run.place == .jeonju)
        #expect(reached == ["수원", "전주"])

        await run.end()
        guard case .finished(let result) = run.phase else { return #expect(Bool(false)) }
        #expect(result.passedCheckpointName == "전주")
        #expect(result.distanceMeters == 17_000)
    }

    @Test func 달리는_동안_저장하고_끝나면_지운다() async throws {
        let coordinator = makeCoordinator()
        coordinator.start(journey: journey)
        let run = try #require(coordinator.activeRun)
        await wait { run.isActive }
        tracker.onDistance?(1_234)
        await wait { file.load()?.distanceMeters == 1_234 }
        let saved = try #require(file.load())
        #expect(saved.id == run.id)
        #expect(saved.journey == journey)

        await run.end()
        #expect(file.load() == nil)
        try await Task.sleep(for: .milliseconds(50))
        #expect(file.load() == nil)
        #expect(records.results.count == 1)
    }

    @Test func 꺼졌던_러닝을_저장된_거리부터_이어_달린다() async throws {
        let saved = snapshot()
        file.save(saved)
        let coordinator = makeCoordinator()
        coordinator.restoreInterruptedRun()
        let run = try #require(coordinator.activeRun)
        #expect(run.asksToResume)
        #expect(run.phase == .paused)
        #expect(run.distanceMeters == 3_000)
        #expect(run.place == .suwon)
        #expect(run.arrivedCheckpointName == nil)
        #expect(records.startDates.isEmpty)

        run.resume()
        await wait { run.phase == .running }
        #expect(tracker.startMeters == 3_000)
        #expect(records.startDates == [saved.startedAt])
        tracker.onDistance?(3_500)
        await run.end()
        let finished = try #require(records.results.first)
        #expect(finished.id == saved.id)
        #expect(finished.result.distanceMeters == 3_500)
        #expect(finished.result.duration >= 900 && finished.result.duration < 960)
        #expect(finished.result.startedAt == saved.startedAt)
        #expect(finished.result.finishedAt > saved.savedAt)
        #expect(file.load() == nil)
    }

    @Test func 이어_달리지_않으면_꺼진_때까지만_남는다() async throws {
        let saved = snapshot()
        file.save(saved)
        let coordinator = makeCoordinator()
        coordinator.restoreInterruptedRun()
        let run = try #require(coordinator.activeRun)
        run.finishInterruptedRun()
        let finished = try #require(records.results.first)
        #expect(finished.result.distanceMeters == 3_000)
        #expect(finished.result.duration == 900)
        #expect(finished.result.finishedAt == saved.savedAt)
        #expect(finished.result.passedCheckpointName == "수원")
        #expect(file.load() == nil)
    }

    @Test func 이어_달릴_때_권한이_없어도_기록을_잃지_않는다() async throws {
        let saved = snapshot()
        file.save(saved)
        tracker.canMeasure = false
        let coordinator = makeCoordinator()
        coordinator.restoreInterruptedRun()
        let run = try #require(coordinator.activeRun)
        run.resume()
        await wait { run.failure != nil }
        run.dismissFailure()
        #expect(run.phase == .paused)
        #expect(file.load() == saved)
        await run.end()
        #expect(records.results.first?.result.distanceMeters == 3_000)
    }

    @Test func 달리지_않았거나_깨진_저장은_되살리지_않는다() throws {
        file.save(snapshot(meters: 0))
        makeCoordinator().restoreInterruptedRun()
        #expect(file.load() == nil)

        try Data("깨진 파일".utf8).write(to: file.url)
        let coordinator = makeCoordinator()
        coordinator.restoreInterruptedRun()
        #expect(coordinator.activeRun == nil)
    }

    @Test func 연결이_끊긴_사이_워치에서_끝낸_러닝은_도착한_기록으로_끝난다() throws {
        let link = NoWatchRunLink()
        let coordinator = RunCoordinator(link: link, makeTracker: { FakeTracker() }, currentJourney: { nil })
        coordinator.records = records
        let watchRunID = UUID()
        link.onStatus?(RunLinkStatus(runID: watchRunID, phase: .running, elapsed: 600, distanceMeters: 2_000, sequence: 1))
        let run = try #require(coordinator.activeRun)

        let end = Date(timeIntervalSince1970: 1_750_000_000)
        func summary(_ id: UUID) -> RunSummary {
            RunSummary(
                id: id.uuidString, distanceMeters: 5_000, durationSeconds: 1_500,
                startedAt: end.addingTimeInterval(-1_500), finishedAt: end
            )
        }
        // 다른 러닝의 기록이 와도 지금 러닝은 그대로입니다.
        coordinator.receiveFinishedRun(summary(UUID()))
        #expect(run.isActive)

        coordinator.receiveFinishedRun(summary(watchRunID))
        #expect(run.isFinished)
        let finished = try #require(records.results.first?.result)
        #expect(finished.distanceMeters == 5_000)
        #expect(finished.duration == 1_500)
        #expect(finished.finishedAt == end)
        #expect(finished.watchRunID == watchRunID)
        #expect(!finished.awaitsWatch)
        #expect(records.watchRuns.count == 2)
    }

    @Test func 워치의_최종_값_없이_끝내면_기다린다고_표시한다() async throws {
        let link = NoWatchRunLink()
        let run = RunSession(
            journey: journey, tracker: tracker, link: link, timing: .init(countdown: 0, watchEndWait: 0)
        )
        var results: [RunResult] = []
        run.onFinish = { results.append($0) }
        run.apply(RunLinkStatus(runID: UUID(), phase: .running, elapsed: 600, distanceMeters: 2_000, sequence: 1))
        await run.end()
        #expect(results.map(\.awaitsWatch) == [true])
    }
}
