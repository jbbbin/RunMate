import Foundation
import Observation
import os

/// 참여한 방 목록과 핀.
///
/// 개인 방 "나의 여정"은 이 기기에만 있고, 친구 방은 `RoomServicing`으로 서버와 맞춥니다.
/// 마지막으로 받은 방을 기기에도 저장해 두어서, 인터넷이 없어도 방과 여정을 볼 수 있습니다.
/// 내 거리는 어느 방이든 이 기기의 러닝 기록에서 계산합니다. 서버 구조는 `docs/data-model.md`에 있습니다.
@MainActor
@Observable
final class RoomStore {
    /// 화면에서 나를 가리키는 ID. 서버에서 받은 방에서는 내 Firebase 사용자 ID를 이 값으로 바꿔 넣습니다.
    /// 그래서 로그인 전에도, 나중에 Apple 로그인을 붙여도 화면은 그대로입니다.
    static let selfID = "me"
    private static let storageKey = "RunMate.rooms.v2"
    private static let blockedKey = "RunMate.blockedMembers.v1"
    static let personalRoomID = "personal"

    private(set) var rooms: [JourneyRoom]
    private(set) var pinnedRoomID: String
    /// 차단한 사람. 사용자 ID → 차단할 때의 닉네임. 이 기기에만 저장합니다.
    private(set) var blockedMembers: [String: String]
    /// 기록을 서버에 저장하고 친구에게 보여 주는 것에 동의했는지.
    private(set) var hasSharingConsent: Bool

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let service: RoomServicing

    // 모든 방에 똑같이 들어가는 내 정보.
    @ObservationIgnored private var nickname: String?
    @ObservationIgnored private var entries: [RunRecordStore.Entry] = []
    @ObservationIgnored private var currentRun: (startedAt: Date, meters: Double)?

    // 서버와 맞추는 동안의 상태.
    @ObservationIgnored private var userID: String?
    @ObservationIgnored private var isSyncing = false
    @ObservationIgnored private var remote: RemoteRooms?
    /// 만들거나 들어왔지만 서버 목록에는 아직 안 보이는 방. 이 사이에 목록에서 빠지지 않게 합니다.
    @ObservationIgnored private var joiningRoomIDs: Set<String> = []
    /// 나갔지만 서버 목록에는 아직 남아 있는 방.
    @ObservationIgnored private var leavingRoomIDs: Set<String> = []
    /// 이미 고쳐 달라고 보낸 내 정보. 서버가 거절해도 같은 요청을 되풀이하지 않게 합니다.
    @ObservationIgnored private var sentCorrections: Set<String> = []
    @ObservationIgnored private var isSendingRun = false
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    private static let log = Logger(subsystem: "RunMate", category: "RoomStore")

    var pinnedRoom: JourneyRoom? {
        rooms.first { $0.id == pinnedRoomID } ?? rooms.first { $0.kind == .personal }
    }

    /// 특정 방에 속하지 않는 화면의 배경. 홈과 같이 핀한 방의 도시를 보여 줍니다.
    var backgroundImageName: String { (pinnedRoom?.location ?? .seoul).imageName }

    private var groupRoomIDs: [String] { rooms.filter { $0.kind == .group }.map(\.id) }

    init(defaults: UserDefaults = .standard, service: RoomServicing? = nil) {
        self.defaults = defaults
        self.service = service ?? FirestoreRoomService()
        blockedMembers = defaults.dictionary(forKey: Self.blockedKey) as? [String: String] ?? [:]
        hasSharingConsent = SharingConsent(defaults: defaults).isGiven
        if let data = defaults.data(forKey: Self.storageKey),
           let saved = try? JSONDecoder().decode(SavedState.self, from: data),
           saved.rooms.filter({ $0.kind == .personal }).count == 1,
           saved.rooms.allSatisfy({ $0.members.contains(where: { $0.id == Self.selfID }) }),
           Set(saved.rooms.map(\.id)).count == saved.rooms.count {
            rooms = saved.rooms
            pinnedRoomID = saved.rooms.contains(where: { $0.id == saved.pinnedRoomID })
                ? saved.pinnedRoomID : Self.personalRoomID
        } else {
            rooms = Self.makeInitialRooms()
            pinnedRoomID = Self.personalRoomID
        }
    }

    // MARK: - 방 바꾸기

    func pin(_ roomID: String) {
        guard rooms.contains(where: { $0.id == roomID }) else { return }
        pinnedRoomID = roomID
        persist()
    }

    func renameRoom(_ roomID: String, to name: String) async throws {
        let name = try Self.validated(name: name)
        guard let room = rooms.first(where: { $0.id == roomID }) else { throw RoomServiceError.roomNotFound }
        if room.kind == .group {
            try requireService()
            try await service.renameRoom(id: roomID, to: name)
        }
        // 기다리는 동안 목록이 바뀌었을 수 있어 다시 찾습니다.
        guard let index = rooms.firstIndex(where: { $0.id == roomID }) else { return }
        rooms[index].name = name
        persist()
    }

    /// 방을 만들고 러닝 탭에 고정합니다.
    @discardableResult
    func createGroup(name: String) async throws -> JourneyRoom {
        let name = try Self.validated(name: name)
        try requireService()
        try requireConsent()
        let room = try await service.createRoom(name: name, nickname: selfNickname)
        userID = room.ownerID
        let journeyRoom = try add(room)
        await startSync()
        return journeyRoom
    }

    /// 초대 코드로 친구의 방에 들어가고 러닝 탭에 고정합니다.
    func joinGroup(inviteCode: String) async throws {
        guard InviteCode.isValid(inviteCode) else { throw RoomValidationError.invalidInviteCode }
        try requireService()
        try requireConsent()
        let roomID = try await service.joinRoom(inviteCode: inviteCode, nickname: selfNickname)
        userID = try await service.signIn()
        if !rooms.contains(where: { $0.id == roomID }) {
            try add(try await service.room(id: roomID))
        }
        pin(roomID)
        await startSync()
    }

    /// 방에서 나갑니다. 지금까지 더한 거리는 방에 남습니다.
    func leaveGroup(_ roomID: String) async throws {
        try requireService()
        let userID = try await service.signIn()
        // 아직 올리지 못한 러닝을 먼저 올립니다. 나간 뒤에는 이 방에 거리를 더할 수 없습니다.
        for entry in entries where hasSharingConsent && !entry.isUploaded && entry.roomIDs.contains(roomID) {
            try await service.addRun(entry.uploadRecord(userID: userID), toRoom: roomID)
        }
        try await service.leaveRoom(id: roomID)
        leavingRoomIDs.insert(roomID)
        joiningRoomIDs.remove(roomID)
        rooms.removeAll { $0.id == roomID }
        fixPin()
        persist()
    }

    /// 이 기간에 끝난 친구들의 기록. 내 기록은 기기에 있는 것을 쓰므로 뺍니다.
    func friendRecords(inRoom roomID: String, during interval: DateInterval) async throws -> [RunRecord] {
        try requireService()
        let userID = try await service.signIn()
        return try await service.records(inRoom: roomID, during: interval)
            .filter { $0.userID != userID && blockedMembers[$0.userID] == nil }
    }

    // MARK: - 신고와 차단

    /// 운영자에게 신고합니다. 서버의 `reports`에 쌓이고, 신고한 사실은 방에 보이지 않습니다.
    /// - Parameter memberID: 방 이름을 신고할 때는 `nil`.
    func report(memberID: String?, inRoom roomID: String, reason: RoomReport.Reason) async throws {
        try requireService()
        guard let room = rooms.first(where: { $0.id == roomID }) else { throw RoomServiceError.roomNotFound }
        // 화면에서는 가려진 이름이라도 실제 이름을 알려야 확인할 수 있습니다.
        let original = remote?.rooms.first { $0.id == roomID }
        let name = if let memberID {
            original?.members[memberID]?.nickname ?? room.members.first { $0.id == memberID }?.nickname
        } else {
            original?.name ?? room.name
        }
        try await service.report(RoomReport(roomID: roomID, memberID: memberID, name: name ?? "", reason: reason))
    }

    /// 이 사람의 닉네임과 활동을 이 기기에서 가립니다. 함께 모은 거리는 여정이 달라지지 않게 그대로 둡니다.
    func block(_ member: RoomMember) {
        guard member.id != Self.selfID, blockedMembers[member.id] == nil else { return }
        blockedMembers[member.id] = member.nickname
        defaults.set(blockedMembers, forKey: Self.blockedKey)
        rooms = rooms.map(hidingBlocked)
        persist()
    }

    func unblock(_ memberID: String) {
        guard let nickname = blockedMembers.removeValue(forKey: memberID) else { return }
        defaults.set(blockedMembers, forKey: Self.blockedKey)
        for room in rooms.indices {
            for index in rooms[room].members.indices where rooms[room].members[index].id == memberID {
                rooms[room].members[index].nickname = nickname
            }
        }
        applyRemote()
        persist()
    }

    private func hidingBlocked(in room: JourneyRoom) -> JourneyRoom {
        var room = room
        for index in room.members.indices where blockedMembers[room.members[index].id] != nil {
            room.members[index].nickname = "차단한 친구"
            room.members[index].isRunning = false
            room.members[index].runningStartedAt = nil
            room.members[index].currentRunMeters = nil
            room.members[index].lastRunMeters = nil
        }
        return room
    }

    // MARK: - 기록 공유 동의

    func giveSharingConsent() {
        SharingConsent(defaults: defaults).give()
        hasSharingConsent = true
        correctMe()
    }

    /// 친구 방에 있는 동안에는 기록을 함께 쓰므로, 모두 나간 뒤에만 철회할 수 있습니다.
    var canWithdrawSharingConsent: Bool { hasSharingConsent && groupRoomIDs.isEmpty }

    func withdrawSharingConsent() {
        guard canWithdrawSharingConsent else { return }
        SharingConsent(defaults: defaults).withdraw()
        hasSharingConsent = false
    }

    private func requireConsent() throws {
        guard hasSharingConsent else { throw RoomServiceError.consentRequired }
    }

    /// 계정을 지운 뒤 처음 켠 상태로 되돌립니다.
    func reset() {
        stopSync()
        nickname = nil
        entries = []
        currentRun = nil
        userID = nil
        joiningRoomIDs = []
        leavingRoomIDs = []
        blockedMembers = [:]
        hasSharingConsent = false
        SharingConsent(defaults: defaults).withdraw()
        defaults.removeObject(forKey: Self.blockedKey)
        defaults.removeObject(forKey: Self.storageKey)
        rooms = Self.makeInitialRooms()
        pinnedRoomID = Self.personalRoomID
    }

    private func requireService() throws {
        guard service.isAvailable else { throw RoomServiceError.notConfigured }
    }

    private static func validated(name: String) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 12 else { throw RoomValidationError.invalidName }
        guard NameFilter.isAllowed(trimmed) else { throw RoomValidationError.inappropriateName }
        return trimmed
    }

    /// 방금 만들거나 들어온 방을 목록에 넣고 고정합니다.
    @discardableResult
    private func add(_ room: RemoteRoom) throws -> JourneyRoom {
        let journeyRoom = applyingSelf(to: try journeyRoom(from: room))
        leavingRoomIDs.remove(room.id)
        joiningRoomIDs.insert(room.id)
        rooms.removeAll { $0.id == room.id }
        rooms.append(journeyRoom)
        pinnedRoomID = room.id
        persist()
        return journeyRoom
    }

    // MARK: - 서버와 맞추기

    /// 참여한 방을 실시간으로 받기 시작합니다. 이미 받는 중이면 아무 일도 하지 않습니다.
    /// 실패해도 기기에 저장된 방은 그대로 보이고, 다음에 앱을 열 때 다시 시도합니다.
    func startSync() async {
        guard service.isAvailable else {
            // 서버 설정이 없는 앱에는 친구 방이 있을 수 없습니다. 예전 버전이 만든 예시 방을 지웁니다.
            if !groupRoomIDs.isEmpty {
                rooms.removeAll { $0.kind == .group }
                fixPin()
                persist()
            }
            return
        }
        guard !isSyncing else { return }
        isSyncing = true
        do {
            userID = try await service.signIn()
        } catch {
            Self.log.error("방을 서버와 맞추지 못했습니다. 다음에 다시 시도합니다: \(error)")
            isSyncing = false
            return
        }
        // 로그인하는 동안 앱이 화면에서 사라졌으면 시작하지 않습니다.
        guard isSyncing else { return }
        sentCorrections = []
        service.observeRooms { [weak self] in self?.receive($0) }
        // 친구 소식이 끊긴 지 5분이 지났는지는 새 소식이 없어도 확인해야 합니다.
        refreshTask = Task { [weak self] in
            while true {
                try? await Task.sleep(for: .seconds(60))
                guard !Task.isCancelled, let self else { return }
                self.applyRemote()
            }
        }
    }

    func stopSync() {
        isSyncing = false
        service.stopObserving()
        refreshTask?.cancel()
        refreshTask = nil
        remote = nil
    }

    private func receive(_ remote: RemoteRooms) {
        self.remote = remote
        joiningRoomIDs.subtract(remote.rooms.map(\.id))
        if remote.isFromServer {
            leavingRoomIDs.formIntersection(Set(remote.rooms.map(\.id)).union(remote.loadingRoomIDs))
        }
        applyRemote()
        correctMe()
    }

    /// 마지막으로 받은 서버 상태를 방 목록에 반영합니다. 여러 번 불러도 됩니다.
    private func applyRemote() {
        guard let remote else { return }
        var incoming: [String: JourneyRoom] = [:]
        for room in remote.rooms where !leavingRoomIDs.contains(room.id) {
            do {
                incoming[room.id] = applyingSelf(to: try journeyRoom(from: room))
            } catch {
                Self.log.error("방을 보여 줄 수 없습니다: \(error)")
            }
        }
        var updated = rooms.compactMap { room -> JourneyRoom? in
            if room.kind == .personal { return room }
            if let new = incoming.removeValue(forKey: room.id) { return new }
            // 서버가 확인한 목록에 없을 때만 지웁니다. 인터넷이 없을 때는 기기에 저장된 방을 그대로 보여 줍니다.
            let mayStay = !remote.isFromServer || remote.loadingRoomIDs.contains(room.id) || joiningRoomIDs.contains(room.id)
            return mayStay ? room : nil
        }
        updated += remote.rooms.compactMap { incoming[$0.id] }
        guard updated != rooms else { return }
        rooms = updated
        fixPin()
        persist()
    }

    /// 서버에 있는 내 정보가 이 기기와 다르면 고칩니다. 닉네임을 바꿨거나, 달리다 앱이 꺼졌던 경우입니다.
    private func correctMe() {
        guard hasSharingConsent, let remote, let userID else { return }
        for room in remote.rooms {
            guard let me = room.members[userID], !leavingRoomIDs.contains(room.id) else { continue }
            if let nickname, me.nickname != nickname, sentCorrections.insert("\(room.id)|\(nickname)").inserted {
                service.updateMe(in: [room.id], .nickname(nickname)) {}
            }
            if me.isRunning, currentRun == nil, sentCorrections.insert("\(room.id)|resting").inserted {
                service.updateMe(in: [room.id], .resting) {}
            }
        }
    }

    private func journeyRoom(from room: RemoteRoom) throws -> JourneyRoom {
        let now = Date.now
        func localID(_ id: String) -> String { id == userID ? Self.selfID : id }
        // 다른 사람이 정한 이름은 앱의 검사를 거치지 않았을 수도 있어 보여 주기 전에 다시 확인합니다.
        return hidingBlocked(in: try JourneyRoom(
            id: room.id, name: NameFilter.isAllowed(room.name) ? room.name : "친구 방", kind: .group, ownerID: localID(room.ownerID),
            members: room.memberIDs.map { id in
                let member = room.members[id]
                let isRunning = member?.isRunning(at: now) ?? false
                return RoomMember(
                    id: localID(id), nickname: member.map(\.nickname).flatMap { NameFilter.isAllowed($0) ? $0 : nil } ?? "친구",
                    isRunning: isRunning,
                    distanceMeters: member?.distanceMeters ?? 0,
                    runningStartedAt: isRunning ? member?.runningStartedAt : nil,
                    currentRunMeters: isRunning ? member?.currentRunMeters : nil,
                    lastRunMeters: member?.lastRunMeters
                )
            },
            inviteCode: room.inviteCode,
            formerMembersMeters: room.members.filter { !room.memberIDs.contains($0.key) }
                .reduce(0) { $0 + $1.value.distanceMeters }
        ))
    }

    // MARK: - 내 정보

    private var selfNickname: String { nickname ?? "나" }

    /// 모든 방에 있는 내 정보를 닉네임과 러닝 기록에 맞춥니다. 여러 번 불러도 결과가 같습니다.
    func updateSelf(nickname: String?, entries: [RunRecordStore.Entry]) {
        self.nickname = nickname
        self.entries = entries
        refreshSelf()
        correctMe()
    }

    /// 러닝을 시작하거나 끝냈을 때 모든 방에서 내 상태를 바꿉니다.
    func setSelfRunning(since startedAt: Date?) {
        let wasRunning = currentRun != nil
        currentRun = startedAt.map { ($0, 0) }
        refreshSelf()
        guard hasSharingConsent else { return }
        if let startedAt {
            service.updateMe(in: groupRoomIDs, .running(since: startedAt, meters: 0)) {}
        } else if wasRunning {
            service.updateMe(in: groupRoomIDs, .resting) {}
        }
    }

    /// 달리는 동안 지금까지 달린 거리를 알립니다.
    func updateSelfRun(meters: Double) {
        guard let startedAt = currentRun?.startedAt else { return }
        currentRun = (startedAt, meters)
        refreshSelf()
        // 인터넷이 끊긴 동안 보낼 것이 쌓이지 않게, 앞의 것이 도착한 뒤에만 다음 것을 보냅니다.
        guard hasSharingConsent, !isSendingRun else { return }
        isSendingRun = true
        service.updateMe(in: groupRoomIDs, .running(since: startedAt, meters: meters)) { [weak self] in
            self?.isSendingRun = false
        }
    }

    private func refreshSelf() {
        let updated = rooms.map(applyingSelf)
        guard updated != rooms else { return }
        rooms = updated
        persist()
    }

    private func applyingSelf(to room: JourneyRoom) -> JourneyRoom {
        var room = room
        guard let index = room.members.firstIndex(where: { $0.id == Self.selfID }) else { return room }
        let mine = entries.filter { $0.roomIDs.contains(room.id) }
        if let nickname { room.members[index].nickname = nickname }
        let meters = mine.reduce(0) { $0 + $1.distanceMeters }
        // 앱을 다시 설치하면 기록을 다 받기 전까지 기기의 합계가 더 작습니다. 그동안은 서버의 거리를 보여 줍니다.
        let serverMeters = remote?.rooms.first { $0.id == room.id }.flatMap { room in userID.flatMap { room.members[$0] } }
        room.members[index].distanceMeters = max(meters, serverMeters?.distanceMeters ?? 0)
        room.members[index].lastRunMeters = mine.max { $0.finishedAt < $1.finishedAt }?.distanceMeters
            ?? serverMeters?.lastRunMeters
        room.members[index].isRunning = currentRun != nil
        room.members[index].runningStartedAt = currentRun?.startedAt
        room.members[index].currentRunMeters = currentRun?.meters
        return room
    }

    // MARK: - 저장

    private func fixPin() {
        if !rooms.contains(where: { $0.id == pinnedRoomID }) { pinnedRoomID = Self.personalRoomID }
    }

    private func persist() {
        // 달리는 중이라는 표시는 저장하지 않습니다. 앱을 다시 켰을 때 예전 상태가 "달리는 중"으로 보이지 않게 하기 위해서입니다.
        let rooms = rooms.map { room in
            var room = room
            for index in room.members.indices {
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

    /// 처음 켰을 때는 개인 방 하나로 시작합니다.
    private static func makeInitialRooms() -> [JourneyRoom] {
        do {
            return [try JourneyRoom(
                id: personalRoomID, name: "나의 여정", kind: .personal, ownerID: selfID,
                members: [RoomMember(id: selfID, nickname: "나")]
            )]
        } catch {
            assertionFailure("기본 방 데이터 검증 실패: \(error)")
            return []
        }
    }
}
