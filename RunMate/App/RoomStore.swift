import Foundation
import Observation

/// 참여한 방 목록과 핀. 지금은 이 기기에만 저장합니다.
/// 방을 서버와 연결할 때 이 안을 Firestore로 바꿉니다. 구조는 `docs/data-model.md`에 있습니다.
@MainActor
@Observable
final class RoomStore {
    /// 이 기기에서 나를 가리키는 ID. 방을 서버와 연결하면 Firebase 사용자 ID로 바뀝니다.
    static let selfID = "preview-self"
    private static let storageKey = "RunMate.rooms.v2"

    private(set) var rooms: [JourneyRoom]
    private(set) var pinnedRoomID: String
    private let defaults: UserDefaults

    var pinnedRoom: JourneyRoom? {
        rooms.first { $0.id == pinnedRoomID } ?? rooms.first { $0.kind == .personal }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.storageKey),
           let saved = try? JSONDecoder().decode(SavedState.self, from: data),
           saved.rooms.filter({ $0.kind == .personal }).count == 1,
           saved.rooms.allSatisfy({ $0.members.contains(where: { $0.id == Self.selfID }) }),
           Set(saved.rooms.map(\.id)).count == saved.rooms.count,
           let personal = saved.rooms.first(where: { $0.kind == .personal }) {
            rooms = saved.rooms
            pinnedRoomID = saved.rooms.contains(where: { $0.id == saved.pinnedRoomID })
                ? saved.pinnedRoomID : personal.id
        } else {
            rooms = Self.makeInitialRooms()
            pinnedRoomID = Self.personalRoomID
        }
    }

    func pin(_ roomID: String) {
        guard rooms.contains(where: { $0.id == roomID }) else { return }
        pinnedRoomID = roomID
        persist()
    }

    /// 서버 방 수정 API가 연결되기 전, 이 기기의 로컬 방 목록만 변경합니다.
    func renameRoom(_ roomID: String, to name: String) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 12 else { throw RoomValidationError.invalidName }
        guard let index = rooms.firstIndex(where: { $0.id == roomID }) else {
            throw RoomStoreError.roomNotFound
        }
        rooms[index].name = trimmed
        persist()
    }

    @discardableResult
    func createGroup(name: String, pinAfterCreating: Bool) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 12 else { throw RoomValidationError.invalidName }
        let room = try JourneyRoom(
            id: UUID().uuidString,
            name: trimmed,
            kind: .group,
            ownerID: Self.selfID,
            members: [RoomMember(id: Self.selfID, nickname: selfNickname)],
            inviteCode: String(format: "%06d", Int.random(in: 0...999_999))
        )
        rooms.append(room)
        if pinAfterCreating { pinnedRoomID = room.id }
        persist()
        return room.id
    }

    /// 서버 초대 API가 연결되기 전, 초대 코드 진입 UI를 검증하기 위한 로컬 방입니다.
    func joinPreviewGroup(inviteCode: String) throws {
        let code = inviteCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !code.isEmpty, code.count <= 12,
              code.allSatisfy({ $0.isLetter || $0.isNumber }) else {
            throw RoomValidationError.invalidInviteCode
        }

        let roomID = "joined-preview-\(code)"
        if rooms.contains(where: { $0.id == roomID }) {
            pin(roomID)
            return
        }

        let room = try JourneyRoom(
            id: roomID,
            name: "초대받은 방",
            kind: .group,
            ownerID: "preview-host-\(code)",
            members: [
                RoomMember(id: "preview-host-\(code)", nickname: "방장"),
                RoomMember(id: Self.selfID, nickname: selfNickname)
            ],
            inviteCode: code
        )
        rooms.append(room)
        pinnedRoomID = room.id
        persist()
    }

    private var selfNickname: String {
        rooms.lazy.flatMap(\.members).first { $0.id == Self.selfID }?.nickname ?? "나"
    }

    /// 모든 방에 있는 내 정보를 닉네임과 러닝 기록에 맞춥니다. 여러 번 불러도 결과가 같습니다.
    func updateSelf(nickname: String?, entries: [RunRecordStore.Entry]) {
        let updated = rooms.map { room in
            var room = room
            guard let index = room.members.firstIndex(where: { $0.id == Self.selfID }) else { return room }
            let mine = entries.filter { $0.roomIDs.contains(room.id) }
            if let nickname { room.members[index].nickname = nickname }
            room.members[index].distanceMeters = mine.reduce(0) { $0 + $1.distanceMeters }
            room.members[index].lastRunMeters = mine.max { $0.finishedAt < $1.finishedAt }?.distanceMeters
            return room
        }
        guard updated != rooms else { return }
        rooms = updated
        persist()
    }

    /// 러닝을 시작하거나 끝냈을 때 모든 방에서 내 상태를 바꿉니다.
    func setSelfRunning(since startedAt: Date?) {
        for index in rooms.indices {
            guard let member = rooms[index].members.firstIndex(where: { $0.id == Self.selfID }) else { continue }
            rooms[index].members[member].isRunning = startedAt != nil
            rooms[index].members[member].runningStartedAt = startedAt
            rooms[index].members[member].currentRunMeters = startedAt == nil ? nil : 0
        }
    }

    private func persist() {
        // 내가 달리는 중이라는 표시는 저장하지 않습니다. 앱이 도중에 꺼져도 "달리는 중"으로 남지 않게 하기 위해서입니다.
        let rooms = rooms.map { room in
            var room = room
            for index in room.members.indices where room.members[index].id == Self.selfID {
                room.members[index].isRunning = false
                room.members[index].runningStartedAt = nil
                room.members[index].currentRunMeters = nil
            }
            return room
        }
        guard let data = try? JSONEncoder().encode(SavedState(rooms: rooms, pinnedRoomID: pinnedRoomID)) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }

    private struct SavedState: Codable {
        let rooms: [JourneyRoom]
        let pinnedRoomID: String
    }

    private static let personalRoomID = "personal"

    /// 처음 켰을 때는 개인 방 하나로 시작합니다.
    private static func makeInitialRooms() -> [JourneyRoom] {
        let me = RoomMember(id: selfID, nickname: "나")
        do {
            var rooms = [
                try JourneyRoom(id: personalRoomID, name: "나의 여정", kind: .personal, ownerID: selfID, members: [me])
            ]
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-RunMateDemoRooms") { rooms.append(try demoRoom(me: me)) }
            #endif
            return rooms
        } catch {
            assertionFailure("기본 방 데이터 검증 실패: \(error)")
            return []
        }
    }

    #if DEBUG
    /// 화면 확인용 그룹 방. 스킴 실행 인자 `-RunMateDemoRooms`를 넣고 앱을 새로 설치하면 생깁니다.
    private static func demoRoom(me: RoomMember) throws -> JourneyRoom {
        let friends: [(name: String, total: Double, run: Double, minutes: Double?)] = [
            ("젠", 9_000, 7_000, 60), ("하르딘", 6_200, 5_200, 30), ("루크", 3_000, 3_000, 15),
            ("클레어", 3_000, 3_000, nil), ("빈", 0, 0, nil)
        ]
        return try JourneyRoom(
            id: "demo-group", name: "시시비비", kind: .group, ownerID: selfID,
            members: [me] + friends.enumerated().map { index, friend in
                RoomMember(
                    id: "demo-friend-\(index)", nickname: friend.name, isRunning: friend.minutes != nil,
                    distanceMeters: friend.total,
                    runningStartedAt: friend.minutes.map { .now.addingTimeInterval(-$0 * 60) },
                    currentRunMeters: friend.minutes == nil ? nil : friend.run,
                    lastRunMeters: friend.run
                )
            },
            inviteCode: "394823"
        )
    }
    #endif
}

private enum RoomStoreError: LocalizedError {
    case roomNotFound

    var errorDescription: String? { "방을 찾을 수 없어요." }
}
