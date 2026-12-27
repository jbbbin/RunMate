import Foundation
import Testing
@testable import RunMate

private func watchRun(
    _ meters: Double, id: UUID = UUID(), endedAgo: TimeInterval = 0, seconds: Int = 1_800, roomIDs: [String]? = nil
) -> RunSummary {
    let end = Date.now.addingTimeInterval(-endedAgo)
    var run = RunSummary(
        id: id.uuidString, distanceMeters: meters, durationSeconds: seconds,
        startedAt: end.addingTimeInterval(-Double(seconds)), finishedAt: end, averageHeartRate: 150
    )
    run.roomIDs = roomIDs
    return run
}

/// iPhone이 핀한 방의 거리를 워치에 알리고, 워치가 보낸 러닝을 한 번만 더하는지.
/// 실제 통신은 iPhone과 워치에서 확인해야 합니다.
@MainActor
struct WatchJourneyTests {
    @MainActor
    private final class FakeChannel: WatchJourneyChannel {
        private(set) var sent: [WatchJourney] = []
        func send(_ journey: WatchJourney) { sent.append(journey) }

        /// 바뀐 값은 잠시 뒤에 보내므로 기다립니다.
        func waitUntilSent(_ count: Int) async {
            for _ in 0..<200 where sent.count < count { try? await Task.sleep(for: .milliseconds(5)) }
        }
    }

    private let personal = RoomStore.personalRoomID
    private let records = RunRecordStore(url: .temporaryDirectory.appending(path: "RunMateTests-\(UUID().uuidString)/r.json"))
    private let rooms = RoomStore(
        defaults: UserDefaults(suiteName: "RunMateTests.\(UUID().uuidString)")!,
        service: DemoRoomService(server: DemoRoomServer(), userID: "uid")
    )
    private var recorder: RunRecorder {
        let file = LocalProfileFile(url: .temporaryDirectory.appending(path: "RunMateTests-\(UUID().uuidString)/Profile.json"))
        return RunRecorder(session: AppSession(records: records, profileFile: file), rooms: rooms, records: records)
    }

    private func result(_ meters: Double, watchRunID: UUID? = nil, awaitsWatch: Bool = false) -> RunResult {
        RunResult(
            distanceMeters: meters, duration: 1_800, startedAt: .now.addingTimeInterval(-1_800), finishedAt: .now,
            source: watchRunID == nil ? .phone : .watch, watchRunID: watchRunID, awaitsWatch: awaitsWatch
        )
    }

    private func meters(in roomID: String) -> Double? {
        rooms.rooms.first { $0.id == roomID }?.totalDistanceMeters
    }

    @Test func 핀한_방의_거리가_바뀔_때만_워치에_알린다() async throws {
        let channel = FakeChannel()
        let sync = WatchJourneySync(rooms: rooms, records: records, channel: channel)
        #expect(channel.sent == [WatchJourney(roomID: personal, totalMeters: 0, roomIDs: [personal])])

        let run = watchRun(4_000)
        recorder.watchRunDidArrive(run)
        await channel.waitUntilSent(2)
        // 거리와 "이 러닝을 기록했다"는 소식이 한꺼번에 가야 워치가 두 번 더하지 않습니다.
        #expect(channel.sent.count == 2)
        #expect(channel.sent.last == WatchJourney(
            roomID: personal, totalMeters: 4_000, roomIDs: [personal], recordedRunIDs: [run.id]
        ))

        // 새 방을 만들면 그 방이 핀되고, 핀을 되돌리면 개인 방의 거리가 다시 갑니다.
        rooms.giveSharingConsent()
        let groupID = try await rooms.createGroup(name: "시시비비").id
        await channel.waitUntilSent(3)
        #expect(channel.sent.last?.roomID == groupID)
        #expect(channel.sent.last?.totalMeters == 0)
        #expect(channel.sent.last?.roomIDs == [personal, groupID])
        rooms.pin(personal)
        await channel.waitUntilSent(4)
        #expect(channel.sent.last?.totalMeters == 4_000)

        // 달리는 중 표시처럼 방의 거리와 상관없는 변화는 보내지 않습니다.
        let count = channel.sent.count
        rooms.setSelfRunning(since: .now)
        try await Task.sleep(for: .milliseconds(50))
        #expect(channel.sent.count == count)
        withExtendedLifetime(sync) {}
    }

    @Test func 워치만으로_달린_기록이_나중에_와도_달릴_때의_방에_더해진다() async throws {
        rooms.giveSharingConsent()
        let groupID = try await rooms.createGroup(name: "시시비비").id
        let run = watchRun(5_000, endedAgo: 7_200, roomIDs: [personal, groupID, "그사이 나간 방"])
        let laterID = try await rooms.createGroup(name: "나중 방").id
        recorder.watchRunDidArrive(run)
        recorder.watchRunDidArrive(run)

        #expect(records.entries.count == 1)
        #expect(records.entries.first?.distanceMeters == 5_000)
        #expect(records.entries.first?.averageHeartRate == 150)
        #expect(records.entries.first?.roomIDs == [personal, groupID])
        #expect(records.entries.first?.shouldUpload() == true)
        #expect(meters(in: personal) == 5_000)
        #expect(meters(in: groupID) == 5_000)
        #expect(meters(in: laterID) == 0)
    }

    @Test func 함께_달린_러닝은_워치가_또_보내도_한_번만_더해진다() {
        let id = UUID()
        recorder.runDidFinish(result(3_000, watchRunID: id), id: UUID())
        recorder.watchRunDidArrive(watchRun(3_000, id: id))
        #expect(records.entries.map(\.id) == [id.uuidString])
        #expect(meters(in: personal) == 3_000)
    }

    @Test func 최종_값을_못_받은_러닝은_워치의_값으로_고친_뒤에_올린다() {
        let id = UUID()
        recorder.runDidFinish(result(3_000, watchRunID: id, awaitsWatch: true), id: UUID())
        #expect(records.entries.first?.shouldUpload() == false)
        #expect(records.entries.first?.shouldUpload(at: .now.addingTimeInterval(RunRecordStore.watchGrace + 60)) == true)
        recorder.watchRunDidArrive(watchRun(4_200, id: id))
        #expect(records.entries.map(\.distanceMeters) == [4_200])
        #expect(records.entries.first?.shouldUpload() == true)
        #expect(meters(in: personal) == 4_200)
    }

    @Test func 두_기기가_따로_잰_같은_러닝은_먼저_온_기록만_남는다() {
        // iPhone 기록이 먼저 있는 경우. 워치에는 기록했다고 알려 다시 보내지 않게 합니다.
        recorder.runDidFinish(result(3_000), id: UUID())
        let same = watchRun(3_100, endedAgo: 20)
        recorder.watchRunDidArrive(same)
        #expect(records.entries.map(\.distanceMeters) == [3_000])
        #expect(records.recordedWatchRunIDs == [same.id])

        // 워치 기록이 먼저 온 경우.
        let other = RunRecordStore(url: .temporaryDirectory.appending(path: "RunMateTests-\(UUID().uuidString)/r.json"))
        other.receive(watchRun(3_100), roomIDs: [personal])
        #expect(!other.add(result(3_000), id: UUID(), roomIDs: [personal]))
        #expect(other.entries.map(\.distanceMeters) == [3_100])

        // 이어서 달린 다른 러닝은 따로 남습니다.
        records.receive(watchRun(2_000, endedAgo: 1_790), roomIDs: [personal])
        #expect(records.entries.count == 2)
    }

    @Test func 보낸_값을_그대로_받고_모르는_값은_무시한다() throws {
        let journey = WatchJourney(roomID: "a", totalMeters: 25_000, roomIDs: ["a", "b"], recordedRunIDs: ["r"])
        let context = try #require(WatchPayload.encode(journey))
        #expect(WatchPayload.decode(WatchJourney.self, from: context) == journey)
        #expect(WatchPayload.decode(WatchJourney.self, from: context.merging(["launch": "x"]) { $1 }) == journey)
        #expect(WatchPayload.decode(WatchJourney.self, from: [:]) == nil)
        #expect(WatchPayload.decode(WatchJourney.self, from: context.merging(["version": 99]) { $1 }) == nil)
        #expect(WatchPayload.decode([RunSummary].self, from: context) == nil)
        let runs = [watchRun(1_000, roomIDs: ["a"]), watchRun(2_000)]
        #expect(WatchPayload.decode([RunSummary].self, from: try #require(WatchPayload.encode(runs))) == runs)
    }
}

/// 워치가 iPhone에 더해질 때까지 러닝을 갖고 있는지.
struct WatchJourneyProgressTests {
    private let before = WatchJourney(roomID: "a", totalMeters: 20_000, roomIDs: ["a", "b"])

    @Test func iPhone이_기록할_때까지_갖고_있다가_뺀다() {
        let run = watchRun(5_000)
        var progress = WatchJourneyProgress(received: before)
        progress.finishRun(run)
        progress.finishRun(run)
        #expect(progress.meters == 25_000)
        #expect(progress.pendingRuns.map(\.roomIDs) == [["a", "b"]])

        // 친구가 달려 방의 거리만 바뀌었다면 아직 갖고 있습니다.
        progress.receive(WatchJourney(roomID: "a", totalMeters: 21_000, roomIDs: ["a", "b"]))
        #expect(progress.meters == 26_000)

        progress.receive(WatchJourney(roomID: "a", totalMeters: 26_000, roomIDs: ["a", "b"], recordedRunIDs: [run.id]))
        #expect(progress.meters == 26_000)
        #expect(progress.pendingRuns.isEmpty)
    }

    @Test func 함께_달려_iPhone_소식이_먼저_와도_두_번_더하지_않는다() {
        let run = watchRun(5_000)
        var progress = WatchJourneyProgress(received: before)
        progress.receive(WatchJourney(roomID: "a", totalMeters: 25_000, roomIDs: ["a", "b"], recordedRunIDs: [run.id]))
        progress.finishRun(run)
        #expect(progress.meters == 25_000)
        #expect(progress.pendingRuns.isEmpty)
    }

    @Test func iPhone과_연결된_적이_없어도_달린_거리가_쌓인다() throws {
        var progress = WatchJourneyProgress()
        progress.finishRun(watchRun(3_000))
        progress.finishRun(watchRun(2_000))
        progress.finishRun(watchRun(0))
        #expect(progress.meters == 5_000)
        #expect(progress.pendingRuns.count == 2)
        // 워치 앱을 껐다 켜도 남습니다.
        let saved = try JSONDecoder().decode(WatchJourneyProgress.self, from: JSONEncoder().encode(progress))
        #expect(saved == progress)
    }

    @Test func 달린_뒤에_핀한_새_방에는_얹지_않는다() {
        var progress = WatchJourneyProgress(received: before)
        progress.finishRun(watchRun(5_000))
        progress.receive(WatchJourney(roomID: "new", totalMeters: 1_000, roomIDs: ["a", "b", "new"]))
        #expect(progress.meters == 1_000)
        progress.receive(WatchJourney(roomID: "b", totalMeters: 7_000, roomIDs: ["a", "b", "new"]))
        #expect(progress.meters == 12_000)
        #expect(progress.pendingRuns.count == 1)
    }
}
