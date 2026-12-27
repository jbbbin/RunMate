import Foundation
import Testing
@testable import RunMate

/// 심사 지침에 맞춰 만든 기능: 이름 거르기, 신고, 차단, 기록 공유 동의, 계정 삭제.
/// 실제 Firebase에서 지워지는지와 보안 규칙은 여기서 확인할 수 없습니다.
@MainActor
struct AppReviewTests {
    private let server = DemoRoomServer()
    private let folder = URL.temporaryDirectory.appending(path: "RunMateTests-\(UUID().uuidString)")

    private func makeRooms(_ userID: String, consents: Bool = true) -> (rooms: RoomStore, service: DemoRoomService, defaults: UserDefaults) {
        let defaults = UserDefaults(suiteName: "RunMateTests.\(UUID().uuidString)")!
        let service = DemoRoomService(server: server, userID: userID)
        let rooms = RoomStore(defaults: defaults, service: service)
        rooms.updateSelf(nickname: userID, entries: [])
        if consents { rooms.giveSharingConsent() }
        return (rooms, service, defaults)
    }

    @Test(arguments: ["시발", "시 1 발", "개새끼야", "FuCk", "f.u.c.k", "ㅅㅂ", "ㅂㅅ아", "ㅅㅣ발", "보지", "ｓｈｉｔ"])
    func 불쾌한_이름은_막는다(name: String) { #expect(!NameFilter.isAllowed(name)) }

    @Test(arguments: ["젠", "시시비비", "다시 발로", "달려보지", "건강간식", "새끼고양이", "Class 5", "여덟글자닉네임요", "123", "🏃‍♀️"])
    func 평범한_이름은_막지_않는다(name: String) { #expect(NameFilter.isAllowed(name)) }

    @Test func 불쾌한_이름은_저장되지_않는다() async throws {
        let session = AppSession(
            records: RunRecordStore(url: folder.appending(path: "r.json")),
            profileFile: LocalProfileFile(url: folder.appending(path: "p.json"))
        )
        #expect(throws: AppError.self) { try session.saveProfile(nickname: "씨발", photoChange: .unchanged) }
        #expect(session.profile == nil)
        let me = makeRooms("젠")
        await #expect(throws: RoomValidationError.self) { try await me.rooms.createGroup(name: "병신들") }
        #expect(server.rooms.isEmpty)
    }

    @Test func 다른_앱이_보낸_불쾌한_이름은_가린다() async throws {
        let me = makeRooms("젠")
        let friend = DemoRoomService(server: server, userID: "friend")
        let room = try await friend.createRoom(name: "씨발", nickname: "병신")
        try await me.rooms.joinGroup(inviteCode: room.inviteCode)
        let joined = try #require(me.rooms.pinnedRoom)
        #expect(joined.name == "친구 방")
        #expect(joined.members.map(\.nickname) == ["친구", "젠"])
        // 신고할 때는 실제 이름을 보냅니다.
        try await me.rooms.report(memberID: "friend", inRoom: room.id, reason: .offensiveName)
        try await me.rooms.report(memberID: nil, inRoom: room.id, reason: .offensiveName)
        #expect(server.reports.map(\.name) == ["병신", "씨발"])
        #expect(server.reports.map(\.memberID) == ["friend", nil])
    }

    @Test func 차단하면_이름과_활동만_가려지고_풀면_돌아온다() async throws {
        let me = makeRooms("젠"), friend = makeRooms("빈")
        let code = try #require(try await me.rooms.createGroup(name: "방").inviteCode)
        try await friend.rooms.joinGroup(inviteCode: code)
        let roomID = try #require(me.rooms.pinnedRoomID)
        try await friend.service.addRun(record("run", userID: "빈", meters: 3_000), toRoom: roomID)
        friend.rooms.setSelfRunning(since: .now)
        let day = DateInterval(start: .now.addingTimeInterval(-86_400), duration: 172_800)

        me.rooms.block(try #require(me.rooms.pinnedRoom?.members.last))
        let hidden = try #require(me.rooms.pinnedRoom?.members.last)
        #expect(hidden.nickname == "차단한 친구")
        #expect(!hidden.isRunning)
        #expect(hidden.recentRunMeters == 0)
        #expect(me.rooms.pinnedRoom?.totalDistanceMeters == 3_000)
        #expect(try await me.rooms.friendRecords(inRoom: roomID, during: day).isEmpty)
        // 새 소식을 받거나 앱을 다시 켜도 가려져 있습니다.
        friend.rooms.updateSelfRun(meters: 500)
        #expect(me.rooms.pinnedRoom?.members.last?.nickname == "차단한 친구")
        #expect(RoomStore(defaults: me.defaults, service: me.service).blockedMembers == ["빈": "빈"])
        // 상대의 화면은 그대로입니다.
        #expect(friend.rooms.pinnedRoom?.members.map(\.nickname) == ["젠", "빈"])

        me.rooms.unblock("빈")
        #expect(me.rooms.pinnedRoom?.members.last?.nickname == "빈")
        #expect(me.rooms.pinnedRoom?.members.last?.isRunning == true)
    }

    @Test func 동의하기_전에는_방을_쓰거나_내_상태를_보내지_않는다() async throws {
        let me = makeRooms("젠", consents: false)
        await #expect(throws: RoomServiceError.consentRequired) { try await me.rooms.createGroup(name: "방") }
        await #expect(throws: RoomServiceError.consentRequired) { try await me.rooms.joinGroup(inviteCode: "123456") }
        me.rooms.setSelfRunning(since: .now)
        me.rooms.updateSelfRun(meters: 100)
        me.rooms.setSelfRunning(since: nil)
        #expect(me.service.sentChanges.isEmpty)

        me.rooms.giveSharingConsent()
        try await me.rooms.createGroup(name: "방")
        #expect(!me.rooms.canWithdrawSharingConsent)
        me.rooms.withdrawSharingConsent()
        #expect(me.rooms.hasSharingConsent)
        try await me.rooms.leaveGroup(me.rooms.pinnedRoomID)
        me.rooms.withdrawSharingConsent()
        #expect(!me.rooms.hasSharingConsent)
    }

    private func record(_ id: String, userID: String, meters: Double, roomIDs: [String] = []) -> RunRecord {
        RunRecord(
            id: id, userID: userID, distanceMeters: meters, durationSeconds: 1_800,
            startedAt: .now.addingTimeInterval(-1_800), finishedAt: .now, roomIDs: roomIDs
        )
    }

    @Test func 계정을_지우면_내_정보는_사라지고_친구의_여정은_그대로다() async throws {
        let me = makeRooms("젠"), friend = makeRooms("빈")
        let records = RunRecordStore(url: folder.appending(path: "RunRecords.json"))
        let file = LocalProfileFile(url: folder.appending(path: "Profile.json"))
        let session = AppSession(
            records: records, roomService: me.service, profileFile: file, consent: SharingConsent(defaults: me.defaults)
        )
        try session.saveProfile(nickname: "젠", photoChange: .unchanged)

        let left = try await friend.rooms.createGroup(name: "나간 방")
        try await me.rooms.joinGroup(inviteCode: try #require(left.inviteCode))
        let stay = try await friend.rooms.createGroup(name: "있는 방")
        try await me.rooms.joinGroup(inviteCode: try #require(stay.inviteCode))
        records.merge([record("run", userID: "젠", meters: 4_000, roomIDs: [RoomStore.personalRoomID, left.id, stay.id])])
        for id in [left.id, stay.id] { try await me.service.addRun(record("run", userID: "젠", meters: 4_000), toRoom: id) }
        try await me.rooms.leaveGroup(left.id)

        // 인터넷이 없으면 아무것도 지우지 않습니다.
        server.isOffline = true
        await #expect(throws: RoomServiceError.offline) { try await session.deleteAccount(rooms: me.rooms) }
        #expect(session.profile != nil)
        #expect(records.entries.count == 1)
        server.isOffline = false

        try await session.deleteAccount(rooms: me.rooms)
        #expect(session.profile == nil)
        #expect(!session.isDeletingAccount)
        #expect(file.load() == nil)
        #expect(RunRecordStore(url: folder.appending(path: "RunRecords.json")).entries.isEmpty)
        #expect(me.rooms.rooms.map(\.id) == [RoomStore.personalRoomID])
        #expect(!RoomStore(defaults: me.defaults, service: me.service).hasSharingConsent)
        for id in [left.id, stay.id] {
            #expect(server.records[id]?.isEmpty == true)
            #expect(server.rooms[id]?.memberIDs == ["빈"])
            #expect(server.rooms[id]?.members["젠"]?.nickname == RemoteMember.formerNickname)
            #expect(server.rooms[id]?.members["젠"]?.lastRunAt == nil)
            #expect(friend.rooms.rooms.first { $0.id == id }?.totalDistanceMeters == 4_000)
        }
    }

    /// 앱 안의 처리방침과 웹에 공개하는 문서가 달라지지 않게 합니다.
    @Test func 웹_처리방침은_앱과_내용이_같다() throws {
        let url = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "docs/privacy-policy.md")
        func plain(_ text: String) -> [String] {
            text.split(separator: "\n").map { $0.trimmingPrefix(#/(?:#+|-|•) /#).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }
        #expect(plain(try String(contentsOf: url, encoding: .utf8)) == plain(ProfileDocumentCopy.privacyPolicy))
    }

    /// 운영자 이름과 이메일은 약관과 처리방침의 맨 아래에 한 번만 나옵니다.
    @Test func 운영자_이름과_이메일은_맨_아래에만_있다() {
        for text in [ProfileDocumentCopy.privacyPolicy, ProfileDocumentCopy.termsOfService] {
            #expect(!text.contains("["))
            #expect(text.hasSuffix("\(AppContact.operatorName)\n• 이메일: \(AppContact.email)"))
            #expect(text.components(separatedBy: AppContact.operatorName).count == 2)
            #expect(text.components(separatedBy: AppContact.email).count == 2)
        }
    }
}
