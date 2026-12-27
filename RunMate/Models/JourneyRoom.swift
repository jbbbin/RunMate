import Foundation

extension JourneyLocation {
    /// 배경 이미지 에셋 이름.
    var imageName: String {
        switch self {
        case .seoul: "SEOUL"
        case .suwon: "SUWON"
        case .jeonju: "JEONJU"
        case .busan: "BUSAN"
        case .jeju: "JEJU"
        case .sahara: "SAHARA"
        case .machuPicchu: "MACHUPICCHU"
        case .pamukkale: "PAMUKKALE"
        case .pinkSandBeach: "PINKSANDBEACH"
        case .uyuni: "UYUNI"
        case .iceland: "ICELAND"
        case .antarctica: "ANTARCTIC"
        }
    }
}

enum JourneyRoomKind: String, Codable {
    case personal
    case group

    var capacity: Int { self == .personal ? 1 : 6 }
}

struct RoomMember: Codable, Identifiable, Equatable {
    let id: String
    var nickname: String
    var isRunning = false
    /// 이 방에 더한 누적 거리(m).
    var distanceMeters: Double? = nil
    var runningStartedAt: Date? = nil
    /// 지금 달리고 있는 거리(m). 달리는 중이 아니면 `nil`.
    var currentRunMeters: Double? = nil
    /// 가장 최근에 끝낸 러닝의 거리(m). 아직 달린 적이 없으면 `nil`.
    var lastRunMeters: Double? = nil

    /// 멤버 카드의 "이번 러닝". 달리는 중이면 지금 거리, 쉬는 중이면 마지막 러닝 거리입니다.
    var recentRunMeters: Double { (isRunning ? currentRunMeters : lastRunMeters) ?? 0 }
}

/// 한 사용자는 여러 방에 참여할 수 있습니다. 핀은 방 공통 속성이 아닌 사용자별 선택입니다.
///
/// 방의 거리는 따로 저장하지 않고 멤버들이 더한 거리의 합으로 구합니다. 지금 도시와 다음 체크포인트도 거기서 나옵니다.
/// 서버 문서 구조는 `docs/data-model.md`에 정리되어 있습니다.
struct JourneyRoom: Codable, Identifiable, Equatable {
    let id: String
    var name: String
    let kind: JourneyRoomKind
    let ownerID: String
    var members: [RoomMember]
    /// 친구를 부를 때 쓰는 숫자 6자리. 개인 방에는 없습니다.
    var inviteCode: String?
    /// 방을 나간 멤버들이 남긴 거리(m). 누가 나가도 여정이 뒤로 가지 않게 합니다.
    var formerMembersMeters: Double

    var capacity: Int { kind.capacity }
    var totalDistanceMeters: Double {
        members.reduce(formerMembersMeters) { $0 + ($1.distanceMeters ?? 0) }
    }
    var position: JourneyPosition { JourneyPosition(totalMeters: totalDistanceMeters) }
    var location: JourneyLocation { position.current }
    var nextCheckpointName: String { position.nextName }
    /// 다음 체크포인트까지 이번 구간의 전체 거리와 그중 달린 거리(m).
    var targetDistanceMeters: Double { position.segmentMeters }
    var completedDistanceMeters: Double { position.completedMeters }
    var progress: Double { min(completedDistanceMeters / targetDistanceMeters, 1) }
    var remainingDistanceMeters: Double { max(targetDistanceMeters - completedDistanceMeters, 0) }

    init(
        id: String,
        name: String,
        kind: JourneyRoomKind,
        ownerID: String,
        members: [RoomMember],
        inviteCode: String? = nil,
        formerMembersMeters: Double = 0
    ) throws {
        guard !id.isEmpty,
              !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !members.isEmpty, members.count <= kind.capacity,
              Set(members.map(\.id)).count == members.count,
              members.allSatisfy({ !$0.id.isEmpty }),
              members.contains(where: { $0.id == ownerID }),
              members.allSatisfy({ ($0.distanceMeters ?? 0).isFinite && ($0.distanceMeters ?? 0) >= 0 }),
              formerMembersMeters.isFinite, formerMembersMeters >= 0 else {
            throw RoomValidationError.invalidRoom
        }
        self.id = id
        self.name = name
        self.kind = kind
        self.ownerID = ownerID
        self.members = members
        self.inviteCode = inviteCode
        self.formerMembersMeters = formerMembersMeters
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, kind, ownerID, members, inviteCode, formerMembersMeters
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            id: values.decode(String.self, forKey: .id),
            name: values.decode(String.self, forKey: .name),
            kind: values.decode(JourneyRoomKind.self, forKey: .kind),
            ownerID: values.decode(String.self, forKey: .ownerID),
            members: values.decode([RoomMember].self, forKey: .members),
            inviteCode: values.decodeIfPresent(String.self, forKey: .inviteCode),
            formerMembersMeters: values.decode(Double.self, forKey: .formerMembersMeters)
        )
    }
}

enum RoomValidationError: LocalizedError {
    case invalidRoom
    case invalidName
    case inappropriateName
    case invalidInviteCode

    var errorDescription: String? {
        switch self {
        case .invalidRoom: return "개인 여정은 1명, 친구 방은 방장을 포함해 최대 6명으로 구성해 주세요."
        case .invalidName: return "방 이름을 1~12자로 입력해 주세요."
        case .inappropriateName: return "사용할 수 없는 말이 들어 있어요. 다른 방 이름을 입력해 주세요."
        case .invalidInviteCode: return "초대 코드 숫자 6자리를 입력해 주세요."
        }
    }
}

extension Double {
    var journeyKilometers: String {
        (self / 1_000).formatted(
            .number.grouping(.never).precision(.fractionLength(0...2)).locale(Locale(identifier: "ko_KR"))
        )
    }
}
