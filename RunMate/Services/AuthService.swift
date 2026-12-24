import FirebaseAuth

@MainActor
struct AuthService {
    private static var signIn: Task<String, Error>?

    var currentUserID: String? {
        guard FirebaseConfiguration.isReady else { return nil }
        return Auth.auth().currentUser?.uid
    }

    func requireUserID() throws -> String {
        try FirebaseConfiguration.requireConfigured()
        guard let userID = currentUserID else { throw AppError.signInRequired }
        return userID
    }

    /// Firebase Console → Authentication → Sign-in method에서 Anonymous를 활성화해야 합니다.
    func signInAnonymously() async throws -> String {
        try FirebaseConfiguration.requireConfigured()
        if let userID = currentUserID { return userID }
        // 기록과 방이 동시에 로그인을 요청해도 게스트 계정이 두 개 생기지 않게 하나로 합칩니다.
        if let signIn = Self.signIn { return try await signIn.value }
        let signIn = Task { try await Auth.auth().signInAnonymously().user.uid }
        Self.signIn = signIn
        defer { Self.signIn = nil }
        return try await signIn.value
    }

    func signOut() throws {
        try FirebaseConfiguration.requireConfigured()
        try Auth.auth().signOut()
    }
}
