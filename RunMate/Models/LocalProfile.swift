import Foundation

/// 이 기기에 저장하는 내 프로필. 인터넷이나 Firebase 설정이 없어도 앱을 쓸 수 있게 여기에 먼저 저장하고,
/// 서버에는 `AppSession`이 나중에 올립니다.
struct LocalProfile: Codable, Equatable {
    static let nicknameLimit = 8

    var nickname: String
    /// 프로필 사진 JPEG.
    var photoData: Data?
    /// 아직 서버에 올리지 않은 변경이 있는지.
    var needsNicknameUpload = true
    var needsPhotoUpload = false

    /// 앞뒤 공백을 빼고 1~8자인지.
    static func isValid(nickname: String) -> Bool {
        let trimmed = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed.count <= nicknameLimit
    }
}

/// `LocalProfile`을 파일로 읽고 씁니다.
struct LocalProfileFile {
    var url = URL.applicationSupportDirectory.appending(path: "Profile.json")

    func load() -> LocalProfile? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(LocalProfile.self, from: data)
    }

    func save(_ profile: LocalProfile) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(profile).write(to: url, options: .atomic)
    }

    func delete() {
        try? FileManager.default.removeItem(at: url)
    }
}
