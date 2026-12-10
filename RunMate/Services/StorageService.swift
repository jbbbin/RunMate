import Foundation
import FirebaseStorage

enum ProfilePhotoChange: Equatable {
    case unchanged
    case replace(Data)
    case remove
}

@MainActor
struct StorageService {
    /// 업로드 성공 후 URL을 UserProfile.profileImageURL에 저장하면 됩니다.
    func uploadProfileImage(jpegData: Data) async throws -> URL {
        guard !jpegData.isEmpty, jpegData.count <= 5 * 1_024 * 1_024,
              jpegData.starts(with: [0xFF, 0xD8, 0xFF]) else {
            throw AppError.invalidImage
        }
        let reference = try profileReference()
        let metadata = StorageMetadata()
        metadata.contentType = "image/jpeg"
        _ = try await reference.putDataAsync(jpegData, metadata: metadata)
        return try await reference.downloadURL()
    }

    func deleteProfileImage() async throws {
        let reference = try profileReference()
        do {
            try await reference.delete()
        } catch let error as NSError where error.domain == StorageErrorDomain
            && error.code == StorageErrorCode.objectNotFound.rawValue {
            // 이미 삭제된 사진에도 같은 요청을 안전하게 재시도할 수 있습니다.
        }
    }

    private func profileReference() throws -> StorageReference {
        let userID = try AuthService().requireUserID()
        return Storage.storage().reference().child("users/\(userID)/profile.jpg")
    }
}
