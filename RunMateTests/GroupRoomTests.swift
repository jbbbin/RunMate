import Foundation
import Testing
@testable import RunMate

/// 같은 가짜 서버에 여러 사람이 접속해 친구 방이 맞게 움직이는지 봅니다.
/// Firestore 규칙과 실제 통신은 여기서 확인할 수 없습니다.
@MainActor
struct GroupRoomTests {
    private let server = DemoRoomServer()

    /// 앱을 켠 한 사람.
    @MainActor
    private final class Person {
        let nickname: String
        let service: DemoRoomService
        let defaults = UserDefaults(suiteName: "RunMateTests.\(UUID().uuidString)")!
        let records = RunRecordStore(url: .temporaryDirectory.appending(path: "RunMateTests-\(UUID().uuidString)/r.json"))
        var rooms: RoomStore

        init(_ nickname: String, on server: DemoRoomServer) {
            self.nickname = nickname
            service = DemoRoomService(server: server, userID: "uid-\(nickname)")
            rooms = RoomStore(defaults: defaults, service: service)
            rooms.updateSelf(nickname: nickname, entries: [])
            rooms.giveSharingConsent()
        }

        var group: JourneyRoom? { rooms.rooms.first { $0.kind == .group } }
        func member(_ nickname: String) -> RoomMember? { group?.members.first { $0.nickname == nickname } }

        /// 러닝을 끝냅니다. `uploads`가 `false`면 인터넷이 없어 기기에만 저장된 상태입니다.
        func run(meters: Double, uploads: Bool = true, end: Date = .now) async throws {
            let id = UUID()
            records.add(RunResult(
                distanceMeters: meters, duration: 1_800, startedAt: end.addingTimeInterval(-1_800), finishedAt: end, source: .phone
            ), id: id, roomIDs: rooms.rooms.map(\.id))
            rooms.updateSelf(nickname: nickname, entries: records.entries)
            guard uploads, let entry = records.entries.first(where: { $0.id == id.uuidString }) else { return }
            for roomID in entry.roomIDs {
                try await service.addRun(entry.uploadRecord(userID: service.userID), toRoom: roomID)
            }
            records.markUploaded(entry.id)
        }

        func restartApp() async {
            rooms.stopSync()
            rooms = RoomStore(defaults: defaults, service: service)
            rooms.updateSelf(nickname: nickname, entries: records.entries)
            await rooms.startSync()
        }
    }

    private func room(of names: String...) async throws -> [Person] {
        let people = names.map { Person($0, on: server) }
        let code = try #require(try await people[0].rooms.createGroup(name: "시시비비").inviteCode)
        for person in people.dropFirst() { try await person.rooms.joinGroup(inviteCode: code) }
        return people
    }

    @Test func 초대_코드로_같은_방에_모인다() async throws {
        let people = try await room(of: "젠", "빈")
        #expect(InviteCode.isValid(people[0].group?.inviteCode ?? ""))
        #expect(people[0].group?.id == people[1].group?.id)
        for person in people {
            #expect(person.group?.members.map(\.nickname) == ["젠", "빈"])
            #expect(person.rooms.pinnedRoom?.id == person.group?.id)
            #expect(person.member(person.nickname)?.id == RoomStore.selfID)
        }
        #expect(people[0].group?.ownerID == RoomStore.selfID)
        #expect(people[1].group?.ownerID == "uid-젠")
    }

    @Test func 없는_코드와_꽉_찬_방은_이유를_알려_준다() async throws {
        let people = try await room(of: "1", "2", "3", "4", "5", "6")
        let late = Person("7", on: server)
        let code = try #require(people[0].group?.inviteCode)
        await #expect(throws: RoomServiceError.roomFull) { try await late.rooms.joinGroup(inviteCode: code) }
        let wrong = code == "000000" ? "111111" : "000000"
        await #expect(throws: RoomServiceError.codeNotFound) { try await late.rooms.joinGroup(inviteCode: wrong) }
        await #expect(throws: RoomValidationError.self) { try await late.rooms.joinGroup(inviteCode: "12345") }
        #expect(late.group == nil)
        // 이미 들어간 방의 코드를 다시 넣으면 그 방이 고정될 뿐입니다.
        try await people[5].rooms.joinGroup(inviteCode: code)
        #expect(people[5].rooms.rooms.count == 2)
    }

    @Test func 멤버들이_달린_거리가_모두에게_더해진다() async throws {
        let people = try await room(of: "젠", "빈")
        try await people[0].run(meters: 7_000)
        try await people[1].run(meters: 5_000)
        for person in people {
            #expect(person.group?.totalDistanceMeters == 12_000)
            #expect(person.group?.location == .suwon)
            #expect(person.member("젠")?.lastRunMeters == 7_000)
            #expect(person.member("빈")?.distanceMeters == 5_000)
        }
    }

    @Test func 같은_러닝을_두_번_보내도_한_번만_더해진다() async throws {
        let people = try await room(of: "젠", "빈")
        try await people[0].run(meters: 7_000)
        let record = people[0].records.entries[0].uploadRecord(userID: "uid-젠")
        try await people[0].service.addRun(record, toRoom: try #require(people[0].group?.id))
        #expect(people[1].group?.totalDistanceMeters == 7_000)
    }

    @Test func 달리는_중과_현재_거리가_친구에게_보인다() async throws {
        let people = try await room(of: "젠", "빈")
        people[0].rooms.setSelfRunning(since: .now)
        people[0].rooms.updateSelfRun(meters: 1_200)
        #expect(people[1].member("젠")?.isRunning == true)
        #expect(people[1].member("젠")?.recentRunMeters == 1_200)
        #expect(people[1].member("빈")?.isRunning == false)
        // 달리는 중인 거리는 끝나기 전까지 방 거리에 넣지 않습니다.
        #expect(people[1].group?.totalDistanceMeters == 0)
        people[0].rooms.setSelfRunning(since: nil)
        #expect(people[1].member("젠")?.isRunning == false)
    }

    @Test func 소식이_5분_넘게_끊기면_쉬는_중으로_본다() {
        let now = Date.now
        let member = RemoteMember(nickname: "젠", isRunning: true, updatedAt: now)
        #expect(member.isRunning(at: now.addingTimeInterval(299)))
        #expect(!member.isRunning(at: now.addingTimeInterval(301)))
    }

    @Test func 달리다_앱이_꺼졌으면_다시_켤_때_쉬는_중으로_고친다() async throws {
        let people = try await room(of: "젠", "빈")
        people[0].rooms.setSelfRunning(since: .now)
        await people[0].restartApp()
        #expect(people[1].member("젠")?.isRunning == false)
        #expect(people[0].member("젠")?.isRunning == false)
    }

    @Test func 닉네임을_바꾸면_친구에게도_바뀐다() async throws {
        let people = try await room(of: "젠", "빈")
        people[0].rooms.updateSelf(nickname: "새이름", entries: [])
        #expect(people[1].member("새이름") != nil)
        #expect(people[1].member("젠") == nil)
    }

    @Test func 방_이름을_바꾸면_친구에게도_바뀐다() async throws {
        let people = try await room(of: "젠", "빈")
        try await people[1].rooms.renameRoom(try #require(people[1].group?.id), to: " 새 방 ")
        #expect(people[0].group?.name == "새 방")
    }

    @Test func 나가도_달린_거리는_남고_방장이_넘어간다() async throws {
        let people = try await room(of: "젠", "빈", "루크")
        let roomID = try #require(people[0].group?.id)
        let code = try #require(people[0].group?.inviteCode)
        // 아직 못 올린 러닝도 나가기 전에 올립니다.
        try await people[0].run(meters: 4_000, uploads: false)
        #expect(people[1].group?.totalDistanceMeters == 0)
        try await people[0].rooms.leaveGroup(roomID)

        #expect(people[0].group == nil)
        #expect(people[0].rooms.pinnedRoom?.kind == .personal)
        #expect(people[0].rooms.pinnedRoom?.totalDistanceMeters == 4_000)
        #expect(people[1].group?.members.map(\.nickname) == ["빈", "루크"])
        #expect(people[1].group?.ownerID == RoomStore.selfID)
        #expect(people[1].group?.totalDistanceMeters == 4_000)

        // 다시 들어와도 거리가 두 번 세어지지 않습니다.
        try await people[0].rooms.joinGroup(inviteCode: code)
        #expect(people[0].group?.totalDistanceMeters == 4_000)
        #expect(people[1].group?.totalDistanceMeters == 4_000)
    }

    @Test func 마지막_사람이_나가면_방이_사라진다() async throws {
        let people = try await room(of: "젠")
        let code = try #require(people[0].group?.inviteCode)
        try await people[0].rooms.leaveGroup(try #require(people[0].group?.id))
        #expect(server.rooms.isEmpty)
        await #expect(throws: RoomServiceError.codeNotFound) { try await people[0].rooms.joinGroup(inviteCode: code) }
    }

    @Test func 인터넷이_없어도_방은_보이고_바꾸기만_실패한다() async throws {
        let people = try await room(of: "젠", "빈")
        try await people[1].run(meters: 3_000)
        let roomID = try #require(people[0].group?.id)
        server.isOffline = true
        await people[0].restartApp()
        #expect(people[0].group?.totalDistanceMeters == 3_000)
        #expect(people[0].rooms.pinnedRoomID == roomID)
        await #expect(throws: RoomServiceError.offline) { try await people[0].rooms.leaveGroup(roomID) }
        await #expect(throws: RoomServiceError.offline) { try await people[0].rooms.createGroup(name: "새 방") }
        #expect(people[0].rooms.rooms.count == 2)
    }

    @Test func 랭킹에는_고른_기간의_친구_기록만_온다() async throws {
        let people = try await room(of: "젠", "빈")
        let roomID = try #require(people[0].group?.id)
        let today = RunPeriod.daily.interval(containing: .now)
        let noon = today.start.addingTimeInterval(12 * 3_600)
        try await people[0].run(meters: 1_000, end: noon)
        try await people[1].run(meters: 2_000, end: noon)
        try await people[1].run(meters: 9_000, end: noon.addingTimeInterval(-3 * 86_400))
        let friends = try await people[0].rooms.friendRecords(inRoom: roomID, during: today)
        #expect(friends.map(\.distanceMeters) == [2_000])
        #expect(friends.first?.userID == people[0].member("빈")?.id)
        // 늦게 올라온 예전 러닝이 "이번 러닝"을 덮어쓰지 않습니다.
        #expect(people[0].member("빈")?.lastRunMeters == 2_000)
    }

    @Test func 초대_코드는_숫자_6자리만_남긴다() {
        #expect(InviteCode.normalize("코드: 123 456 78") == "123456")
        #expect(!InviteCode.isValid("１２３４５６"))
        #expect((0..<50).allSatisfy { _ in InviteCode.isValid(InviteCode.random()) })
    }
}
