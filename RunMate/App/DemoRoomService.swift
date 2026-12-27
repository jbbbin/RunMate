#if DEBUG
import Foundation

/// 메모리에만 있는 가짜 방 서버. 자동 테스트와 화면 확인에 씁니다. `FirestoreRoomService`와 같은 규칙으로 동작합니다.
@MainActor
final class DemoRoomServer {
    fileprivate(set) var rooms: [String: RemoteRoom] = [:]
    fileprivate(set) var records: [String: [String: RunRecord]] = [:]
    fileprivate var observers: [ObjectIdentifier: () -> Void] = [:]
    fileprivate(set) var reports: [RoomReport] = []
    /// `true`면 모든 요청이 인터넷 오류로 실패합니다.
    var isOffline = false

    fileprivate func change(_ roomID: String, _ body: (inout RemoteRoom) -> Void) {
        guard var room = rooms[roomID] else { return }
        body(&room)
        rooms[roomID] = room
        notify()
    }

    fileprivate func notify() { observers.values.forEach { $0() } }

    /// 화면 확인용 서버. 스킴 실행 인자 `-RunMateDemoServer`로 켭니다.
    /// 코드 `394823`은 친구 5명이 있는 방, `666666`은 6명이 다 찬 방입니다.
    static func sample() -> DemoRoomServer {
        let server = DemoRoomServer()
        let friends: [(name: String, total: Double, run: Double, minutes: Double?)] = [
            ("젠", 9_000, 5_000, 60), ("하르딘", 6_200, 5_200, 30), ("루크", 3_000, 3_000, 15),
            ("여덟글자닉네임요", 3_000, 3_000, nil), ("빈", 0, 0, nil), ("클레어", 1_000, 1_000, nil)
        ]
        for (code, name, count) in [("394823", "시시비비", 5), ("666666", "꽉 찬 방", 6)] {
            var room = RemoteRoom(
                id: "demo-\(code)", name: name, ownerID: "friend-0", inviteCode: code, memberIDs: [], members: [:]
            )
            for (index, friend) in friends.prefix(count).enumerated() {
                let id = "friend-\(index)"
                room.memberIDs.append(id)
                room.members[id] = RemoteMember(
                    nickname: friend.name, distanceMeters: friend.total, lastRunMeters: friend.run,
                    isRunning: friend.minutes != nil,
                    runningStartedAt: friend.minutes.map { .now.addingTimeInterval(-$0 * 60) },
                    currentRunMeters: friend.minutes == nil ? nil : friend.run, updatedAt: .now
                )
                guard friend.total > 0 else { continue }
                server.records[room.id, default: [:]][id] = RunRecord(
                    id: id, userID: id, distanceMeters: friend.total, durationSeconds: 3_600,
                    startedAt: .now.addingTimeInterval(-7_200), finishedAt: .now.addingTimeInterval(-3_600)
                )
            }
            server.rooms[room.id] = room
        }
        // 첫 번째 친구는 앱을 켜 둔 동안 계속 달립니다.
        Task {
            while true {
                try? await Task.sleep(for: .seconds(3))
                server.change("demo-394823") {
                    $0.members["friend-0"]?.currentRunMeters? += 100
                    $0.members["friend-0"]?.updatedAt = .now
                }
            }
        }
        return server
    }
}

/// `DemoRoomServer`에 접속한 한 사람.
@MainActor
final class DemoRoomService: RoomServicing {
    let server: DemoRoomServer
    let userID: String
    /// 서버에 보낸 내 정보. 테스트에서 확인합니다.
    private(set) var sentChanges: [RemoteMemberChange] = []

    init(server: DemoRoomServer, userID: String) {
        self.server = server
        self.userID = userID
    }

    var isAvailable: Bool { true }

    func signIn() async throws -> String {
        guard !server.isOffline else { throw RoomServiceError.offline }
        return userID
    }

    func createRoom(name: String, nickname: String) async throws -> RemoteRoom {
        _ = try await signIn()
        var code = InviteCode.random()
        while server.rooms.values.contains(where: { $0.inviteCode == code }) { code = InviteCode.random() }
        let room = RemoteRoom(
            id: UUID().uuidString, name: name, ownerID: userID, inviteCode: code,
            memberIDs: [userID], members: [userID: RemoteMember(nickname: nickname)]
        )
        server.rooms[room.id] = room
        server.notify()
        return room
    }

    func joinRoom(inviteCode: String, nickname: String) async throws -> String {
        _ = try await signIn()
        guard let room = server.rooms.values.first(where: { $0.inviteCode == inviteCode }) else {
            throw RoomServiceError.codeNotFound
        }
        guard !room.memberIDs.contains(userID) else { return room.id }
        guard room.memberIDs.count < JourneyRoomKind.group.capacity else { throw RoomServiceError.roomFull }
        server.change(room.id) {
            $0.memberIDs.append(userID)
            var me = $0.members[userID] ?? RemoteMember(nickname: nickname)
            me.nickname = nickname
            me.leftAt = nil
            $0.members[userID] = me
        }
        return room.id
    }

    func room(id: String) async throws -> RemoteRoom {
        _ = try await signIn()
        guard let room = server.rooms[id], room.memberIDs.contains(userID) else { throw RoomServiceError.roomNotFound }
        return room
    }

    func renameRoom(id: String, to name: String) async throws {
        _ = try await room(id: id)
        server.change(id) { $0.name = name }
    }

    func leaveRoom(id: String) async throws {
        let remaining = try await room(id: id).memberIDs.filter { $0 != userID }
        guard let first = remaining.first else {
            server.rooms[id] = nil
            return server.notify()
        }
        server.change(id) {
            $0.memberIDs = remaining
            if $0.ownerID == userID { $0.ownerID = first }
            $0.members[userID]?.isRunning = false
            $0.members[userID]?.leftAt = .now
            $0.members[userID]?.nickname = RemoteMember.formerNickname
            $0.members[userID]?.lastRunMeters = nil
            $0.members[userID]?.lastRunAt = nil
        }
    }

    func report(_ report: RoomReport) async throws {
        _ = try await room(id: report.roomID)
        server.reports.append(report)
    }

    func eraseMe(runs: [RunRecord]) async throws {
        _ = try await signIn()
        for room in server.rooms.values where room.memberIDs.contains(userID) { try await leaveRoom(id: room.id) }
        for run in runs {
            for roomID in run.roomIDs { if let id = run.id { server.records[roomID]?[id] = nil } }
        }
    }

    func observeRooms(_ onChange: @escaping (RemoteRooms) -> Void) {
        let notify = { [server, userID] in
            let mine = server.rooms.values.filter { $0.memberIDs.contains(userID) }.sorted { $0.id < $1.id }
            onChange(RemoteRooms(rooms: mine, isFromServer: !server.isOffline))
        }
        server.observers[ObjectIdentifier(self)] = notify
        notify()
    }

    func stopObserving() { server.observers[ObjectIdentifier(self)] = nil }

    func updateMe(in roomIDs: [String], _ change: RemoteMemberChange, completion: @escaping () -> Void) {
        sentChanges.append(change)
        for id in roomIDs {
            server.change(id) {
                guard var me = $0.members[userID] else { return }
                switch change {
                case .running(let startedAt, let meters):
                    me.isRunning = true
                    me.runningStartedAt = startedAt
                    me.currentRunMeters = meters
                    me.updatedAt = .now
                case .resting:
                    me.isRunning = false
                    me.runningStartedAt = nil
                    me.currentRunMeters = nil
                    me.updatedAt = .now
                case .nickname(let nickname):
                    me.nickname = nickname
                }
                $0.members[userID] = me
            }
        }
        completion()
    }

    func addRun(_ record: RunRecord, toRoom roomID: String) async throws {
        _ = try await signIn()
        guard let id = record.id, server.rooms[roomID]?.memberIDs.contains(userID) == true,
              server.records[roomID]?[id] == nil else { return }
        server.records[roomID, default: [:]][id] = record
        server.change(roomID) {
            $0.members[userID]?.distanceMeters += record.distanceMeters
            guard record.finishedAt >= $0.members[userID]?.lastRunAt ?? .distantPast else { return }
            $0.members[userID]?.lastRunMeters = record.distanceMeters
            $0.members[userID]?.lastRunAt = record.finishedAt
        }
    }

    func records(inRoom roomID: String, during interval: DateInterval) async throws -> [RunRecord] {
        _ = try await room(id: roomID)
        return Array((server.records[roomID] ?? [:]).values).finished(in: interval)
    }
}
#endif
