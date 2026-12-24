import Foundation
import Testing
@testable import RunMate

/// 워치가 핀한 방과 같은 도시를 보여 주는지. 실제 통신은 iPhone과 워치에서 확인해야 합니다.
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

    private let records = RunRecordStore(url: .temporaryDirectory.appending(path: "RunMateTests-\(UUID().uuidString)/r.json"))
    private let rooms = RoomStore(
        defaults: UserDefaults(suiteName: "RunMateTests.\(UUID().uuidString)")!,
        service: DemoRoomService(server: DemoRoomServer(), userID: "uid")
    )

    private func run(meters: Double) {
        records.add(RunResult(
            distanceMeters: meters, duration: 1_800, startedAt: .now.addingTimeInterval(-1_800), finishedAt: .now, source: .watch
        ), id: UUID(), roomIDs: rooms.rooms.map(\.id))
        rooms.updateSelf(nickname: "젠", entries: records.entries)
    }

    @Test func 핀한_방의_거리가_바뀔_때만_워치에_알린다() async throws {
        let channel = FakeChannel()
        let sync = WatchJourneySync(rooms: rooms, channel: channel)
        #expect(channel.sent == [WatchJourney(roomID: RoomStore.personalRoomID, totalMeters: 0)])

        run(meters: 4_000)
        await channel.waitUntilSent(2)
        #expect(channel.sent.last == WatchJourney(roomID: RoomStore.personalRoomID, totalMeters: 4_000))

        // 새 방을 만들면 그 방이 핀되고, 핀을 되돌리면 개인 방의 거리가 다시 갑니다.
        let groupID = try await rooms.createGroup(name: "시시비비").id
        await channel.waitUntilSent(3)
        #expect(channel.sent.last == WatchJourney(roomID: groupID, totalMeters: 0))
        rooms.pin(RoomStore.personalRoomID)
        await channel.waitUntilSent(4)
        #expect(channel.sent.last == WatchJourney(roomID: RoomStore.personalRoomID, totalMeters: 4_000))

        // 달리는 중 표시처럼 방의 거리와 상관없는 변화는 보내지 않습니다.
        let count = channel.sent.count
        rooms.setSelfRunning(since: .now)
        try await Task.sleep(for: .milliseconds(50))
        #expect(channel.sent.count == count)
        withExtendedLifetime(sync) {}
    }

    @Test func 보낸_값을_그대로_받고_모르는_값은_무시한다() {
        let journey = WatchJourney(roomID: "a", totalMeters: 25_000)
        #expect(WatchJourney(context: journey.context) == journey)
        #expect(WatchJourney(context: journey.context.merging(["launch": "x"]) { $1 }) == journey)
        #expect(WatchJourney(context: [:]) == nil)
        #expect(WatchJourney(context: journey.context.merging(["version": 99]) { $1 }) == nil)
        #expect(WatchJourney(context: journey.context.merging(["totalMeters": -1.0]) { $1 }) == nil)
    }

    @Test func 같이_달린_거리를_두_번_세지_않는다() {
        let before = WatchJourney(roomID: "a", totalMeters: 20_000)
        let after = WatchJourney(roomID: "a", totalMeters: 25_000)
        var start = WatchJourneyProgress()
        start.receive(before)

        // 워치가 먼저 더하고 iPhone 소식이 나중에 온 경우.
        var progress = start
        progress.finishRun(startedFrom: start, runMeters: 5_000)
        #expect(progress.meters == 25_000)
        progress.receive(after)
        #expect(progress.meters == 25_000)

        // iPhone 소식이 먼저 온 경우.
        progress = start
        progress.receive(after)
        progress.finishRun(startedFrom: start, runMeters: 5_000)
        #expect(progress.meters == 25_000)
    }

    @Test func 이미_받은_값이_다시_와도_워치로_달린_거리를_지우지_않는다() {
        let journey = WatchJourney(roomID: "a", totalMeters: 20_000)
        var progress = WatchJourneyProgress()
        progress.receive(journey)
        progress.finishRun(startedFrom: progress, runMeters: 3_000)
        progress.receive(journey)
        #expect(progress.meters == 23_000)
        // 친구가 달려 방의 거리가 바뀌면 iPhone의 값을 따릅니다.
        progress.receive(WatchJourney(roomID: "a", totalMeters: 24_000))
        #expect(progress.meters == 24_000)
    }

    @Test func 달리는_사이에_방이_바뀌면_새_방의_거리를_따른다() {
        var start = WatchJourneyProgress()
        start.receive(WatchJourney(roomID: "a", totalMeters: 80_000))
        var progress = start
        progress.receive(WatchJourney(roomID: "b", totalMeters: 1_000))
        progress.finishRun(startedFrom: start, runMeters: 5_000)
        #expect(progress.meters == 1_000)
    }
}
