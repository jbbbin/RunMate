import Foundation

/// 러닝 기록을 서버에 저장하고 같은 방 친구에게 보여 주는 것에 동의했는지.
///
/// Apple Watch로 잰 거리는 건강 정보라서, 동의하기 전에는 기록을 기기 밖으로 보내지 않습니다.
struct SharingConsent {
    private static let key = "RunMate.sharingConsent.agreedAt"
    var defaults: UserDefaults = .standard

    var isGiven: Bool { defaults.object(forKey: Self.key) is Date }

    func give() { defaults.set(Date.now, forKey: Self.key) }
    func withdraw() { defaults.removeObject(forKey: Self.key) }
}
