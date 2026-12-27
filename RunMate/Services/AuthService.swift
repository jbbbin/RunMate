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

    /// 게스트 계정을 지웁니다. 이 계정의 문서를 모두 지운 뒤에 불러야 합니다.
    func deleteUser() async throws {
        guard FirebaseConfiguration.isReady, let user = Auth.auth().currentUser else { return }
        do {
            try await user.delete()
        } catch let error as NSError where error.domain == AuthErrorDomain && [
            AuthErrorCode.requiresRecentLogin.rawValue, AuthErrorCode.userNotFound.rawValue, AuthErrorCode.userTokenExpired.rawValue
        ].contains(error.code) {
            // 게스트 계정은 다시 로그인할 방법이 없습니다. 이때는 연결된 정보가 없는 빈 번호만 남기고 이 기기에서 지웁니다.
            try Auth.auth().signOut()
        }
    }
}
