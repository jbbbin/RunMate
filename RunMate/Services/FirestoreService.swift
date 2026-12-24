import Foundation
import FirebaseFirestore

@MainActor
struct FirestoreService {
    private let auth = AuthService()

    /// 프로필 문서가 없으면 만들고, 있으면 닉네임만 바꿉니다.
    func saveNickname(_ nickname: String) async throws {
        let document = Firestore.firestore().collection("users").document(try auth.requireUserID())
        if try await document.getDocument().exists {
            try await document.updateData(["nickname": nickname])
        } else {
            try await document.setData(try Firestore.Encoder().encode(UserProfile(nickname: nickname)))
        }
    }

    /// `nil`이면 사진을 지웁니다.
    func savePhotoURL(_ url: URL?) async throws {
        try await Firestore.firestore().collection("users").document(try auth.requireUserID())
            .updateData(["profileImageURL": url?.absoluteString ?? FieldValue.delete()])
    }

    func fetchRunRecords() async throws -> [RunRecord] {
        let userID = try auth.requireUserID()
        let snapshot = try await Firestore.firestore()
            .collection("users").document(userID).collection("runRecords")
            .order(by: "startedAt", descending: true)
            .limit(to: 100)
            .getDocuments()
        return try snapshot.documents.map {
            var record = try $0.data(as: RunRecord.self)
            record.id = $0.documentID
            return record
        }
    }

    /// 기록을 내 문서에 저장합니다. 문서 ID가 러닝 번호라서 같은 기록을 두 번 올려도 하나만 남습니다.
    func saveRunRecord(_ record: RunRecord) async throws {
        let userID = try auth.requireUserID()
        guard let id = record.id, record.userID == userID,
              record.distanceMeters.isFinite, record.distanceMeters > 0,
              record.durationSeconds > 0,
              record.finishedAt >= record.startedAt else {
            throw AppError.invalidRunRecord
        }
        let document = Firestore.firestore()
            .collection("users").document(userID).collection("runRecords").document(id)
        try await document.setData(try Firestore.Encoder().encode(record))
    }
}
