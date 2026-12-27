import Foundation
import FirebaseFirestore

/// Firestore: users/{Firebase Auth UID}
struct UserProfile: Codable, Identifiable {
    @DocumentID var id: String?
    var nickname: String
    var profileImageURL: URL?
    var createdAt: Date = .now
}
