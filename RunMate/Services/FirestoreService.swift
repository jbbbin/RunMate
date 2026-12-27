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

    func fetchRunRecords(source: FirestoreSource = .default) async throws -> [RunRecord] {
        let userID = try auth.requireUserID()
        let snapshot = try await Firestore.firestore()
            .collection("users").document(userID).collection("runRecords")
            .order(by: "startedAt", descending: true)
            .getDocuments(source: source)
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

    /// 서버에 저장한 프로필 사진이 있는지.
    func hasPhoto() async throws -> Bool {
        let document = Firestore.firestore().collection("users").document(try auth.requireUserID())
        return try await document.getDocument(source: .server).get("profileImageURL") != nil
    }

    /// 내 러닝 기록과 프로필 문서를 모두 지웁니다.
    func deleteUser() async throws {
        let user = Firestore.firestore().collection("users").document(try auth.requireUserID())
        let records = try await user.collection("runRecords").getDocuments(source: .server)
        try await Firestore.delete(records.documents.map(\.reference) + [user])
    }

    /// 이 기기에 남아 있는 서버 문서의 사본을 지웁니다.
    func clearCache() async throws {
        let firestore = Firestore.firestore()
        try await firestore.terminate()
        try await firestore.clearPersistence()
    }
}

extension Firestore {
    /// 문서를 모두 지웁니다. 인터넷이 없으면 기다리지 않고 실패하도록 트랜잭션으로 나눠 보냅니다.
    static func delete(_ documents: [DocumentReference]) async throws {
        for start in stride(from: 0, to: documents.count, by: 400) {
            let part = documents[start..<min(start + 400, documents.count)]
            _ = try await firestore().runTransaction { transaction, _ in
                part.forEach { transaction.deleteDocument($0) }
                return nil
            }
        }
    }
}
