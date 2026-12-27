import Foundation
import Testing
@testable import RunMate

@MainActor
struct RunRecordingTests {
    private let folder = URL.temporaryDirectory.appending(path: "RunMateTests-\(UUID().uuidString)")
    private var recordsURL: URL { folder.appending(path: "RunRecords.json") }

    private func result(meters: Double, seconds: TimeInterval = 1_800, end: Date = Date(timeIntervalSince1970: 1_800_000_000)) -> RunResult {
        RunResult(
            distanceMeters: meters, duration: seconds, startedAt: end.addingTimeInterval(-seconds), finishedAt: end, source: .watch,
            averageHeartRate: 142
        )
    }

    private func makeRooms() -> RoomStore {
        RoomStore(
            defaults: UserDefaults(suiteName: "RunMateTests.\(UUID().uuidString)")!,
            service: DemoRoomService(server: DemoRoomServer(), userID: "uid")
        )
    }

    @Test func 저장한_기록은_앱을_다시_켜도_남는다() {
        let store = RunRecordStore(url: recordsURL)
        #expect(store.add(result(meters: 5_000), id: UUID(), roomIDs: ["a", "b"]))

        let reopened = RunRecordStore(url: recordsURL)
        #expect(reopened.entries == store.entries)
        #expect(reopened.entries.first?.averageHeartRate == 142)
        #expect(reopened.records(inRoom: "b").first?.distanceMeters == 5_000)
        #expect(reopened.records(inRoom: "c").isEmpty)
    }

    @Test func 심박수는_서버에_올리지_않는다() {
        let store = RunRecordStore(url: recordsURL)
        store.add(result(meters: 5_000), id: UUID(), roomIDs: [])
        let upload = store.entries[0].uploadRecord(userID: "uid")
        #expect(upload.averageHeartRate == nil)
        #expect(upload.distanceMeters == 5_000)
    }

    @Test func 같은_러닝은_한_번만_저장한다() {
        let store = RunRecordStore(url: recordsURL)
        let id = UUID()
        #expect(store.add(result(meters: 5_000), id: id, roomIDs: []))
        #expect(!store.add(result(meters: 5_000), id: id, roomIDs: []))
        #expect(store.entries.count == 1)
    }

    @Test func 거리나_시간이_없으면_저장하지_않는다() {
        let store = RunRecordStore(url: recordsURL)
        #expect(!store.add(result(meters: 0), id: UUID(), roomIDs: []))
        #expect(!store.add(result(meters: 100, seconds: 0), id: UUID(), roomIDs: []))
        #expect(store.entries.isEmpty)
    }

    @Test func 깨진_파일은_지우지_않고_옮겨_둔다() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("깨진 파일".utf8).write(to: recordsURL)

        let store = RunRecordStore(url: recordsURL)
        #expect(store.entries.isEmpty)
        store.add(result(meters: 1_000), id: UUID(), roomIDs: [])
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path())
        #expect(files.contains { $0.contains("broken") })
    }

    @Test func 서버_기록을_합쳐도_겹치지_않는다() {
        let store = RunRecordStore(url: recordsURL)
        let id = UUID()
        store.add(result(meters: 5_000), id: id, roomIDs: ["a"])
        let mine = store.entries[0].record(userID: "uid")
        var other = mine
        other.id = "other"
        store.merge([mine, other])
        #expect(store.entries.count == 2)
        #expect(store.entries.first { $0.id == "other" }?.isUploaded == true)
        #expect(store.entries.first { $0.id == id.uuidString }?.isUploaded == false)
    }

    @Test func 한_번_달리면_참여한_모든_방에_더해진다() async throws {
        let store = RunRecordStore(url: recordsURL)
        let rooms = makeRooms()
        rooms.giveSharingConsent()
        let groupID = try await rooms.createGroup(name: "시시비비").id
        store.add(result(meters: 6_000), id: UUID(), roomIDs: rooms.rooms.map(\.id))
        store.add(result(meters: 5_000), id: UUID(), roomIDs: rooms.rooms.map(\.id))
        rooms.updateSelf(nickname: "젠", entries: store.entries)
        rooms.updateSelf(nickname: "젠", entries: store.entries)

        #expect(rooms.rooms.count == 2)
        for room in rooms.rooms {
            #expect(room.totalDistanceMeters == 11_000)
            #expect(room.location == .suwon)
            #expect(room.members[0].nickname == "젠")
        }

        // 나중에 만든 방에는 그전에 달린 거리가 들어가지 않습니다.
        let laterID = try await rooms.createGroup(name: "새 방").id
        #expect(rooms.backgroundImageName == "SEOUL")
        rooms.pin(groupID)
        rooms.updateSelf(nickname: "젠", entries: store.entries)
        #expect(rooms.rooms.first { $0.id == laterID }?.totalDistanceMeters == 0)
        #expect(rooms.pinnedRoomID == groupID)
        #expect(rooms.backgroundImageName == "SUWON")
    }

    @Test func 달리다_앱이_꺼져도_달리는_중으로_남지_않는다() async throws {
        let defaults = UserDefaults(suiteName: "RunMateTests.\(UUID().uuidString)")!
        let rooms = RoomStore(defaults: defaults)
        rooms.setSelfRunning(since: .now)
        #expect(rooms.rooms[0].members[0].isRunning)
        try await rooms.renameRoom(rooms.rooms[0].id, to: "여정")
        #expect(!RoomStore(defaults: defaults).rooms[0].members[0].isRunning)
    }

    @Test func 러닝을_끝내면_기록과_방_거리가_함께_바뀐다() {
        let store = RunRecordStore(url: recordsURL)
        let rooms = makeRooms()
        let session = AppSession(records: store, profileFile: LocalProfileFile(url: folder.appending(path: "Profile.json")))
        let recorder = RunRecorder(session: session, rooms: rooms, records: store)
        recorder.runDidStart(at: .now)
        #expect(rooms.rooms[0].members[0].isRunning)
        recorder.runDidFinish(result(meters: 3_000), id: UUID())
        #expect(!rooms.rooms[0].members[0].isRunning)
        #expect(store.entries.count == 1)
        #expect(rooms.rooms[0].totalDistanceMeters == 3_000)
        #expect(rooms.rooms[0].members[0].recentRunMeters == 3_000)
    }
}

@MainActor
struct LocalProfileTests {
    @Test func 닉네임은_1자에서_8자까지다() {
        #expect(!LocalProfile.isValid(nickname: "  "))
        #expect(LocalProfile.isValid(nickname: " 젠 "))
        #expect(LocalProfile.isValid(nickname: "여덟글자닉네임요"))
        #expect(!LocalProfile.isValid(nickname: "아홉글자닉네임이요"))
    }

    @Test func 프로필은_앱을_다시_켜도_남는다() throws {
        let folder = URL.temporaryDirectory.appending(path: "RunMateTests-\(UUID().uuidString)")
        let file = LocalProfileFile(url: folder.appending(path: "Profile.json"))
        let records = RunRecordStore(url: folder.appending(path: "RunRecords.json"))
        let session = AppSession(records: records, profileFile: file)
        #expect(session.profile == nil)
        try session.saveProfile(nickname: " 젠 ", photoChange: .replace(Data([1])))
        #expect(AppSession(records: records, profileFile: file).profile?.nickname == "젠")
        #expect(AppSession(records: records, profileFile: file).profile?.photoData == Data([1]))
        #expect(throws: (any Error).self) { try session.saveProfile(nickname: "", photoChange: .unchanged) }
    }
}
