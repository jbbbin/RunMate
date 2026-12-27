import FirebaseAuth
import FirebaseFirestore
import Foundation
import os

/// 친구 방을 Firestore에 저장합니다. 문서 구조는 `docs/data-model.md`, 접근 규칙은 `Firebase/firestore.rules`에 있습니다.
///
/// 방 만들기·입장·나가기·거리 더하기는 트랜잭션으로 묶어서 일부만 저장되는 일이 없게 합니다.
/// 트랜잭션은 인터넷이 없으면 실패하므로, 나중에 몰래 실행되는 일도 없습니다.
@MainActor
final class FirestoreRoomService: RoomServicing {
    private let auth = AuthService()
    private var onChange: ((RemoteRooms) -> Void)?
    private var roomsListener: ListenerRegistration?
    private var memberListeners: [String: ListenerRegistration] = [:]
    private var roomDocuments: [(id: String, data: RoomDocument)] = []
    private var members: [String: [String: RemoteMember]] = [:]
    private var isFromServer = false
    nonisolated private static let log = Logger(subsystem: "RunMate", category: "FirestoreRoomService")

    var isAvailable: Bool { FirebaseConfiguration.isReady }

    func signIn() async throws -> String {
        try await Self.translatingErrors { try await auth.signInAnonymously() }
    }

    // MARK: - 만들기, 들어가기, 나가기

    func createRoom(name: String, nickname: String) async throws -> RemoteRoom {
        let userID = try await signIn()
        // 6자리 코드는 우연히 겹칠 수 있어, 이미 쓰는 코드면 다른 코드로 다시 만듭니다.
        for _ in 0..<10 {
            let room = RemoteRoom(
                id: Refs.rooms.document().documentID, name: name, ownerID: userID, inviteCode: InviteCode.random(),
                memberIDs: [userID], members: [userID: RemoteMember(nickname: nickname)]
            )
            if try await Self.create(room, nickname: nickname) { return room }
        }
        throw RoomServiceError.failed
    }

    /// 코드가 이미 쓰이고 있으면 아무것도 저장하지 않고 `false`를 돌려줍니다.
    nonisolated private static func create(_ room: RemoteRoom, nickname: String) async throws -> Bool {
        try await transaction { transaction in
            let code = Refs.inviteCode(room.inviteCode)
            guard try !transaction.getDocument(code).exists else { return false }
            transaction.setData([
                "name": room.name, "ownerID": room.ownerID, "inviteCode": room.inviteCode,
                "memberIDs": room.memberIDs, "createdAt": FieldValue.serverTimestamp()
            ], forDocument: Refs.room(room.id))
            transaction.setData(newMember(nickname: nickname), forDocument: Refs.member(room.ownerID, in: room.id))
            transaction.setData(["roomID": room.id], forDocument: code)
            return true
        }
    }

    func joinRoom(inviteCode: String, nickname: String) async throws -> String {
        let userID = try await signIn()
        do {
            guard let roomID = try await Self.join(inviteCode: inviteCode, userID: userID, nickname: nickname) else {
                throw RoomServiceError.codeNotFound
            }
            return roomID
        } catch let error as NSError where error.isFirestore(.permissionDenied) {
            // 코드는 맞는데 규칙이 거절하는 경우는 6명이 다 찼을 때뿐입니다.
            throw RoomServiceError.roomFull
        }
    }

    nonisolated private static func join(inviteCode: String, userID: String, nickname: String) async throws -> String? {
        try await transaction(translatesErrors: false) { transaction -> String? in
            guard let roomID = try transaction.getDocument(Refs.inviteCode(inviteCode)).get("roomID") as? String else {
                return nil
            }
            let memberReference = Refs.member(userID, in: roomID)
            let member = try transaction.getDocument(memberReference)
            if member.exists {
                guard member.get("leftAt") is Timestamp else { return roomID }
                // 나갔다가 다시 들어오면 예전에 더한 거리를 이어 갑니다.
                transaction.updateData(["nickname": nickname, "leftAt": FieldValue.delete()], forDocument: memberReference)
            } else {
                transaction.setData(newMember(nickname: nickname), forDocument: memberReference)
            }
            transaction.updateData(["memberIDs": FieldValue.arrayUnion([userID])], forDocument: Refs.room(roomID))
            return roomID
        }
    }

    func room(id: String) async throws -> RemoteRoom {
        try await Self.translatingErrors {
            let document = try await Refs.room(id).getDocument()
            guard document.exists else { throw RoomServiceError.roomNotFound }
            let members = try await Refs.members(of: id).getDocuments()
            return try document.data(as: RoomDocument.self).room(id: id, members: Self.decode(members))
        }
    }

    func renameRoom(id: String, to name: String) async throws {
        _ = try await signIn()
        try await Self.rename(id: id, name: name)
    }

    nonisolated private static func rename(id: String, name: String) async throws {
        // 인터넷이 없을 때 기다리지 않고 바로 실패하도록 트랜잭션을 씁니다.
        try await transaction { transaction in
            transaction.updateData(["name": name], forDocument: Refs.room(id))
        }
    }

    func leaveRoom(id: String) async throws {
        try await Self.leave(roomID: id, userID: try await signIn())
    }

    nonisolated private static func leave(roomID: String, userID: String) async throws {
        try await transaction { transaction in
            let room = try transaction.getDocument(Refs.room(roomID)).data(as: RoomDocument.self)
            guard room.memberIDs.contains(userID) else { return }
            let remaining = room.memberIDs.filter { $0 != userID }
            guard let first = remaining.first else {
                transaction.deleteDocument(Refs.member(userID, in: roomID))
                transaction.deleteDocument(Refs.inviteCode(room.inviteCode))
                transaction.deleteDocument(Refs.room(roomID))
                return
            }
            transaction.updateData([
                "memberIDs": remaining,
                // 방장이 나가면 가장 먼저 들어온 멤버가 방장이 됩니다.
                "ownerID": room.ownerID == userID ? first : room.ownerID
            ], forDocument: Refs.room(roomID))
            var fields = restingFields
            fields["leftAt"] = FieldValue.serverTimestamp()
            // 여정이 뒤로 가지 않게 거리만 남기고, 누가 언제 달렸는지는 지웁니다.
            fields["nickname"] = RemoteMember.formerNickname
            fields["lastRunMeters"] = FieldValue.delete()
            fields["lastRunAt"] = FieldValue.delete()
            transaction.updateData(fields, forDocument: Refs.member(userID, in: roomID))
        }
    }

    // MARK: - 실시간으로 받기

    func observeRooms(_ onChange: @escaping (RemoteRooms) -> Void) {
        stopObserving()
        guard let userID = auth.currentUserID else { return }
        self.onChange = onChange
        // 서버가 확인한 목록인지 알아야 해서 메타데이터 변경도 받습니다. 문서를 더 읽지는 않습니다.
        roomsListener = Refs.rooms.whereField("memberIDs", arrayContains: userID)
            .addSnapshotListener(includeMetadataChanges: true) { [weak self] snapshot, error in
                if let error { Self.log.error("방 목록을 받지 못했습니다: \(error)") }
                guard let self, let snapshot else { return }
                self.receiveRooms(snapshot)
            }
    }

    func stopObserving() {
        roomsListener?.remove()
        roomsListener = nil
        memberListeners.values.forEach { $0.remove() }
        memberListeners = [:]
        roomDocuments = []
        members = [:]
        isFromServer = false
        onChange = nil
    }

    private func receiveRooms(_ snapshot: QuerySnapshot) {
        isFromServer = !snapshot.metadata.isFromCache
        roomDocuments = snapshot.documents.compactMap { document in
            do {
                return (document.documentID, try document.data(as: RoomDocument.self))
            } catch {
                Self.log.error("방 문서를 읽지 못했습니다: \(error)")
                return nil
            }
        }
        let ids = Set(roomDocuments.map(\.id))
        for id in memberListeners.keys where !ids.contains(id) {
            memberListeners.removeValue(forKey: id)?.remove()
            members[id] = nil
        }
        for id in ids where memberListeners[id] == nil {
            memberListeners[id] = Refs.members(of: id).addSnapshotListener { [weak self] snapshot, error in
                guard let self else { return }
                if let error {
                    // 오류가 난 리스너는 다시 살아나지 않으므로, 다음 방 목록 소식이 오면 새로 답니다.
                    Self.log.error("멤버를 받지 못했습니다: \(error)")
                    self.memberListeners.removeValue(forKey: id)?.remove()
                    return
                }
                guard let snapshot, self.memberListeners[id] != nil else { return }
                self.members[id] = Self.decode(snapshot)
                self.notify()
            }
        }
        notify()
    }

    private func notify() {
        onChange?(RemoteRooms(
            rooms: roomDocuments.compactMap { room in members[room.id].map { room.data.room(id: room.id, members: $0) } },
            loadingRoomIDs: Set(roomDocuments.map(\.id).filter { members[$0] == nil }),
            isFromServer: isFromServer
        ))
    }

    nonisolated private static func decode(_ snapshot: QuerySnapshot) -> [String: RemoteMember] {
        var members: [String: RemoteMember] = [:]
        for document in snapshot.documents {
            do {
                // 방금 보낸 서버 시각은 아직 비어 있으므로 예상 시각으로 채웁니다.
                members[document.documentID] = try document.data(as: RemoteMember.self, with: .estimate)
            } catch {
                log.error("멤버 문서를 읽지 못했습니다: \(error)")
            }
        }
        return members
    }

    // MARK: - 내 상태와 기록

    func updateMe(in roomIDs: [String], _ change: RemoteMemberChange, completion: @escaping () -> Void) {
        guard let userID = auth.currentUserID, !roomIDs.isEmpty else { return completion() }
        let fields: [String: Any] = switch change {
        case .running(let startedAt, let meters):
            [
                "isRunning": true, "runningStartedAt": Timestamp(date: startedAt),
                "currentRunMeters": meters, "updatedAt": FieldValue.serverTimestamp()
            ]
        case .resting: Self.restingFields
        case .nickname(let nickname): ["nickname": nickname]
        }
        let group = DispatchGroup()
        for roomID in roomIDs {
            group.enter()
            // 방마다 따로 보내서, 한 방이 사라졌어도 다른 방에는 전해지게 합니다.
            Refs.member(userID, in: roomID).updateData(fields) { error in
                if let error { Self.log.error("내 상태를 보내지 못했습니다: \(error)") }
                group.leave()
            }
        }
        group.notify(queue: .main, execute: completion)
    }

    func addRun(_ record: RunRecord, toRoom roomID: String) async throws {
        let userID = try await signIn()
        guard record.userID == userID, let runID = record.id else { throw AppError.invalidRunRecord }
        try await Self.add(record, runID: runID, roomID: roomID)
    }

    nonisolated private static func add(_ record: RunRecord, runID: String, roomID: String) async throws {
        try await transaction { transaction in
            let memberReference = Refs.member(record.userID, in: roomID)
            let member = try transaction.getDocument(memberReference)
            guard member.exists, !(member.get("leftAt") is Timestamp) else { return }
            let recordReference = Refs.records(of: roomID).document(runID)
            guard try !transaction.getDocument(recordReference).exists else { return }

            transaction.setData(try Firestore.Encoder().encode(RoomRunDocument(record)), forDocument: recordReference)
            var fields: [String: Any] = ["distanceMeters": FieldValue.increment(record.distanceMeters)]
            // 늦게 올라온 예전 러닝이 "이번 러닝"을 덮어쓰지 않게 합니다.
            let lastRunAt = (member.get("lastRunAt") as? Timestamp)?.dateValue() ?? .distantPast
            if record.finishedAt >= lastRunAt {
                fields["lastRunMeters"] = record.distanceMeters
                fields["lastRunAt"] = Timestamp(date: record.finishedAt)
            }
            transaction.updateData(fields, forDocument: memberReference)
        }
    }

    func records(inRoom roomID: String, during interval: DateInterval) async throws -> [RunRecord] {
        try await Self.translatingErrors {
            let snapshot = try await Refs.records(of: roomID)
                .whereField("finishedAt", isGreaterThanOrEqualTo: Timestamp(date: interval.start))
                .whereField("finishedAt", isLessThan: Timestamp(date: interval.end))
                .getDocuments()
            return try snapshot.documents.map { try $0.data(as: RoomRunDocument.self).record(id: $0.documentID) }
        }
    }

    // MARK: - 신고, 계정 삭제

    func report(_ report: RoomReport) async throws {
        try await Self.send(report, from: try await signIn())
    }

    nonisolated private static func send(_ report: RoomReport, from userID: String) async throws {
        try await transaction { transaction in
            var fields: [String: Any] = [
                "reporterID": userID, "roomID": report.roomID, "name": report.name,
                "reason": report.reason.rawValue, "createdAt": FieldValue.serverTimestamp()
            ]
            if let memberID = report.memberID { fields["memberID"] = memberID }
            transaction.setData(fields, forDocument: Firestore.firestore().collection("reports").document())
        }
    }

    func eraseMe(runs: [RunRecord]) async throws {
        // 로그인한 적이 없으면 서버에 지울 것도 없습니다.
        guard let userID = auth.currentUserID else { return }
        stopObserving()
        try await Self.translatingErrors {
            let rooms = try await Refs.rooms.whereField("memberIDs", arrayContains: userID).getDocuments(source: .server)
            for room in rooms.documents { try await Self.leave(roomID: room.documentID, userID: userID) }
            try await Firestore.delete(runs.flatMap { run in
                run.roomIDs.filter { $0 != RoomStore.personalRoomID }.compactMap { roomID in
                    run.id.map { Refs.records(of: roomID).document($0) }
                }
            })
        }
    }

    // MARK: - 공통

    nonisolated private static var restingFields: [String: Any] {
        [
            "isRunning": false, "runningStartedAt": FieldValue.delete(),
            "currentRunMeters": FieldValue.delete(), "updatedAt": FieldValue.serverTimestamp()
        ]
    }

    nonisolated private static func newMember(nickname: String) -> [String: Any] {
        ["nickname": nickname, "distanceMeters": 0, "isRunning": false, "joinedAt": FieldValue.serverTimestamp()]
    }

    /// `body`는 충돌하면 여러 번 실행될 수 있고, 메인 스레드가 아닌 곳에서 불립니다.
    @discardableResult
    nonisolated private static func transaction<T>(
        translatesErrors: Bool = true, _ body: @escaping (Transaction) throws -> T
    ) async throws -> T {
        do {
            let result = try await Firestore.firestore().runTransaction { transaction, errorPointer in
                do {
                    return Box(value: try body(transaction))
                } catch {
                    errorPointer?.pointee = error as NSError
                    return nil
                }
            }
            guard let box = result as? Box<T> else { throw RoomServiceError.failed }
            return box.value
        } catch {
            throw translatesErrors ? translate(error) : (error as NSError).isFirestore(.permissionDenied) ? error : translate(error)
        }
    }

    private final class Box<T> {
        let value: T
        init(value: T) { self.value = value }
    }

    private static func translatingErrors<T>(_ body: () async throws -> T) async throws -> T {
        do { return try await body() } catch { throw translate(error) }
    }

    /// 화면에 그대로 보여 줄 수 있는 오류로 바꿉니다.
    nonisolated private static func translate(_ error: Error) -> Error {
        if error is RoomServiceError { return error }
        if case AppError.firebaseNotConfigured = error { return RoomServiceError.notConfigured }
        log.error("방 요청에 실패했습니다: \(error)")
        let error = error as NSError
        if error.isFirestore(.unavailable) || error.isFirestore(.deadlineExceeded)
            || (error.domain == AuthErrorDomain && error.code == AuthErrorCode.networkError.rawValue) {
            return RoomServiceError.offline
        }
        if error.isFirestore(.notFound) { return RoomServiceError.roomNotFound }
        return RoomServiceError.failed
    }
}

private extension NSError {
    func isFirestore(_ code: FirestoreErrorCode.Code) -> Bool {
        domain == FirestoreErrorDomain && self.code == code.rawValue
    }
}

/// 문서 위치.
private enum Refs {
    static var rooms: CollectionReference { Firestore.firestore().collection("rooms") }
    static func room(_ id: String) -> DocumentReference { rooms.document(id) }
    static func members(of roomID: String) -> CollectionReference { room(roomID).collection("members") }
    static func member(_ userID: String, in roomID: String) -> DocumentReference { members(of: roomID).document(userID) }
    static func records(of roomID: String) -> CollectionReference { room(roomID).collection("records") }
    static func inviteCode(_ code: String) -> DocumentReference {
        Firestore.firestore().collection("inviteCodes").document(code)
    }
}

/// Firestore: `rooms/{roomID}`
private struct RoomDocument: Decodable {
    let name: String
    let ownerID: String
    let inviteCode: String
    let memberIDs: [String]

    func room(id: String, members: [String: RemoteMember]) -> RemoteRoom {
        RemoteRoom(id: id, name: name, ownerID: ownerID, inviteCode: inviteCode, memberIDs: memberIDs, members: members)
    }
}

/// Firestore: `rooms/{roomID}/records/{runID}`. 다른 방의 ID와 심박수는 친구에게 보내지 않습니다.
private struct RoomRunDocument: Codable {
    let userID: String
    let distanceMeters: Double
    let durationSeconds: Int
    let startedAt: Date
    let finishedAt: Date

    init(_ record: RunRecord) {
        userID = record.userID
        distanceMeters = record.distanceMeters
        durationSeconds = record.durationSeconds
        startedAt = record.startedAt
        finishedAt = record.finishedAt
    }

    func record(id: String) -> RunRecord {
        RunRecord(
            id: id, userID: userID, distanceMeters: distanceMeters, durationSeconds: durationSeconds,
            startedAt: startedAt, finishedAt: finishedAt
        )
    }
}
