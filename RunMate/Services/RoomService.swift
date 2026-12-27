import Foundation

/// 서버에 있는 방 하나. 사람은 모두 Firebase 사용자 ID로 가리킵니다.
struct RemoteRoom: Equatable {
    let id: String
    var name: String
    var ownerID: String
    var inviteCode: String
    /// 지금 참여 중인 사람들. 들어온 순서입니다.
    var memberIDs: [String]
    /// 나간 사람까지 포함한 멤버 정보. 키는 사용자 ID입니다.
    var members: [String: RemoteMember]
}

/// Firestore: `rooms/{roomID}/members/{uid}`
struct RemoteMember: Codable, Equatable {
    var nickname: String
    /// 이 방에 더한 누적 거리(m).
    var distanceMeters: Double = 0
    var lastRunMeters: Double?
    var lastRunAt: Date?
    var isRunning = false
    var runningStartedAt: Date?
    var currentRunMeters: Double?
    /// 달리는 중 상태를 마지막으로 보낸 시각.
    var updatedAt: Date?
    /// 방을 나간 시각. 나가도 거리가 남도록 문서를 지우지 않습니다.
    var leftAt: Date?

    /// 나간 사람의 닉네임 자리에 남기는 말. 거리만 남기고 누구였는지는 지웁니다.
    static let formerNickname = "나간 친구"

    /// 앱이 도중에 꺼지면 "달리는 중"이 그대로 남으므로, 소식이 이만큼 끊기면 쉬는 중으로 봅니다.
    static let runningTimeout: TimeInterval = 5 * 60

    func isRunning(at date: Date) -> Bool {
        guard isRunning, let updatedAt else { return false }
        return date.timeIntervalSince(updatedAt) < Self.runningTimeout
    }
}

/// 내가 참여한 방들의 지금 상태.
struct RemoteRooms: Equatable {
    var rooms: [RemoteRoom] = []
    /// 참여는 확인됐지만 멤버 정보를 아직 받는 중인 방.
    var loadingRoomIDs: Set<String> = []
    /// 서버가 확인해 준 목록인지. 인터넷이 없어 기기에 남은 값을 읽었으면 `false`입니다.
    var isFromServer = true
}

/// 방에 있는 내 정보 중 바꿀 것.
enum RemoteMemberChange: Equatable {
    case running(since: Date, meters: Double)
    case resting
    case nickname(String)
}

/// 부적절한 이름이나 행동을 운영자에게 알리는 신고 한 건.
struct RoomReport: Equatable {
    enum Reason: String, CaseIterable, Identifiable {
        case offensiveName, impersonation, harassment, fakeDistance

        var id: Self { self }
        var title: String {
            switch self {
            case .offensiveName: "불쾌한 이름"
            case .impersonation: "다른 사람 사칭"
            case .harassment: "괴롭힘"
            case .fakeDistance: "거리 조작"
            }
        }
    }

    var roomID: String
    /// 신고하는 멤버. 방 이름을 신고할 때는 `nil`입니다.
    var memberID: String?
    /// 신고할 때 보인 닉네임이나 방 이름. 나중에 바꿔도 확인할 수 있게 함께 보냅니다.
    var name: String
    var reason: Reason
}

/// 친구 방을 서버와 주고받는 창구. 실제 앱은 `FirestoreRoomService`, 테스트는 `DemoRoomService`를 씁니다.
@MainActor
protocol RoomServicing: AnyObject {
    /// 서버를 쓸 수 있게 설정되어 있는지.
    var isAvailable: Bool { get }
    /// 게스트 계정으로 로그인하고 내 사용자 ID를 돌려줍니다.
    func signIn() async throws -> String

    func createRoom(name: String, nickname: String) async throws -> RemoteRoom
    /// 들어간 방의 ID를 돌려줍니다. 이미 들어가 있는 방이면 그대로 성공합니다.
    func joinRoom(inviteCode: String, nickname: String) async throws -> String
    func room(id: String) async throws -> RemoteRoom
    func renameRoom(id: String, to name: String) async throws
    func leaveRoom(id: String) async throws

    /// 내가 참여한 방이 바뀔 때마다 알려 줍니다. `stopObserving()`을 부르면 멈춥니다.
    func observeRooms(_ onChange: @escaping (RemoteRooms) -> Void)
    func stopObserving()

    /// 여러 방에 있는 내 정보를 바꿉니다. 부른 순서대로 보내고, 모두 보내면 `completion`을 부릅니다.
    func updateMe(in roomIDs: [String], _ change: RemoteMemberChange, completion: @escaping () -> Void)
    /// 끝난 러닝을 방에 더합니다. 같은 러닝을 여러 번 보내도 한 번만 더해집니다. 참여 중이 아닌 방이면 아무 일도 하지 않습니다.
    func addRun(_ record: RunRecord, toRoom roomID: String) async throws
    /// 이 기간에 끝난 모든 멤버의 기록.
    func records(inRoom roomID: String, during interval: DateInterval) async throws -> [RunRecord]

    func report(_ report: RoomReport) async throws
    /// 계정을 지울 때 모든 방에서 나가고, 방에 있는 내 기록을 지웁니다. 도중에 실패하면 처음부터 다시 불러도 됩니다.
    /// - Parameter runs: 지금까지 달린 모든 기록. 이미 나간 방의 기록도 여기 적힌 방 ID로 찾습니다.
    func eraseMe(runs: [RunRecord]) async throws
}

enum RoomServiceError: LocalizedError, Equatable {
    case notConfigured
    case consentRequired
    case offline
    case codeNotFound
    case roomFull
    case roomNotFound
    case failed

    var errorDescription: String? {
        switch self {
        case .notConfigured: "친구 방은 서버를 연결한 뒤에 쓸 수 있어요."
        case .consentRequired: "친구 방을 쓰려면 기록 공유에 동의해 주세요."
        case .offline: "인터넷 연결을 확인하고 다시 시도해 주세요."
        case .codeNotFound: "이 코드로 만든 방이 없어요. 숫자 6자리를 다시 확인해 주세요."
        case .roomFull: "이미 6명이 모두 찬 방이에요."
        case .roomNotFound: "방을 찾을 수 없어요."
        case .failed: "잠시 후 다시 시도해 주세요."
        }
    }
}
