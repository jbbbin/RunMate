import Foundation
import Observation
import os

/// 내 계정과 프로필. 이 기기에 저장한 값이 기준이고, 서버에는 `sync()`가 뒤따라 올립니다.
///
/// 로그인 화면은 없습니다. Firebase가 준비되어 있으면 게스트(익명) 계정을 자동으로 만듭니다.
/// 나중에 Apple 로그인을 붙일 때는 이 게스트 계정에 연결(link)하면 사용자 ID와 기록이 그대로 이어집니다.
@MainActor
@Observable
final class AppSession {
    private(set) var userID: String?
    /// 닉네임을 아직 정하지 않았으면 `nil`. 이때는 닉네임 설정 화면을 보여 줍니다.
    private(set) var profile: LocalProfile?

    @ObservationIgnored private let records: RunRecordStore
    @ObservationIgnored private let profileFile: LocalProfileFile
    @ObservationIgnored private let roomService: RoomServicing
    @ObservationIgnored private let auth = AuthService()
    @ObservationIgnored private let firestore = FirestoreService()
    @ObservationIgnored private let storage = StorageService()
    @ObservationIgnored private var isSyncing = false
    /// 서버 기록은 앱을 다시 설치했을 때만 필요하므로 앱을 켤 때 한 번만 가져옵니다.
    @ObservationIgnored private var hasFetchedRecords = false
    /// 올리는 도중에 새 변경이 생겨 한 번 더 올려야 하는지.
    @ObservationIgnored private var needsAnotherSync = false
    private static let log = Logger(subsystem: "RunMate", category: "AppSession")

    init(records: RunRecordStore, roomService: RoomServicing? = nil, profileFile: LocalProfileFile = LocalProfileFile()) {
        self.records = records
        self.roomService = roomService ?? FirestoreRoomService()
        self.profileFile = profileFile
        profile = profileFile.load()
    }

    /// 닉네임과 사진을 이 기기에 저장합니다. 서버에 올리는 것은 기다리지 않습니다.
    func saveProfile(nickname: String, photoChange: ProfilePhotoChange) throws {
        guard LocalProfile.isValid(nickname: nickname) else { throw AppError.invalidNickname }
        let trimmed = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        var updated = profile ?? LocalProfile(nickname: trimmed)
        if updated.nickname != trimmed {
            updated.nickname = trimmed
            updated.needsNicknameUpload = true
        }
        switch photoChange {
        case .unchanged:
            break
        case .replace(let data):
            updated.photoData = data
            updated.needsPhotoUpload = true
        case .remove:
            updated.photoData = nil
            updated.needsPhotoUpload = true
        }
        try profileFile.save(updated)
        profile = updated
        Task { await sync() }
    }

    /// 아직 올리지 않은 프로필과 기록을 서버에 올리고, 서버에만 있는 기록을 가져옵니다.
    /// 실패하면 변경 표시가 남아 있어 다음에 앱을 열거나 러닝을 끝낼 때 다시 시도합니다.
    func sync() async {
        guard FirebaseConfiguration.isReady, profile != nil else { return }
        guard !isSyncing else {
            needsAnotherSync = true
            return
        }
        isSyncing = true
        defer { isSyncing = false }
        repeat {
            needsAnotherSync = false
            do {
                let userID = try await auth.signInAnonymously()
                self.userID = userID
                try await uploadNickname()
                for entry in records.entries where entry.shouldUpload() {
                    let record = entry.uploadRecord(userID: userID)
                    // 방마다 한 번만 더해지므로, 도중에 실패하면 처음부터 다시 보내도 됩니다.
                    for roomID in entry.roomIDs where roomID != RoomStore.personalRoomID { try await roomService.addRun(record, toRoom: roomID) }
                    try await firestore.saveRunRecord(record)
                    records.markUploaded(entry.id)
                }
                if !hasFetchedRecords {
                    records.merge(try await firestore.fetchRunRecords())
                    hasFetchedRecords = true
                }
            } catch {
                Self.log.error("서버에 올리지 못했습니다. 다음에 다시 시도합니다: \(error)")
            }
            // 사진은 Storage가 아직 켜져 있지 않아도 나머지에 영향을 주지 않도록 따로 올립니다.
            await uploadPhoto()
        } while needsAnotherSync
    }

    private func uploadNickname() async throws {
        guard let profile, profile.needsNicknameUpload else { return }
        try await firestore.saveNickname(profile.nickname)
        update { if $0.nickname == profile.nickname { $0.needsNicknameUpload = false } }
    }

    private func uploadPhoto() async {
        guard userID != nil, let profile, !profile.needsNicknameUpload, profile.needsPhotoUpload else { return }
        do {
            if let data = profile.photoData {
                try await firestore.savePhotoURL(try await storage.uploadProfileImage(jpegData: data))
            } else {
                try await storage.deleteProfileImage()
                try await firestore.savePhotoURL(nil)
            }
            update { if $0.photoData == profile.photoData { $0.needsPhotoUpload = false } }
        } catch {
            Self.log.error("프로필 사진을 올리지 못했습니다: \(error)")
        }
    }

    private func update(_ change: (inout LocalProfile) -> Void) {
        guard var updated = profile else { return }
        change(&updated)
        profile = updated
        do {
            try profileFile.save(updated)
        } catch {
            Self.log.error("프로필을 저장하지 못했습니다: \(error)")
        }
    }
}
