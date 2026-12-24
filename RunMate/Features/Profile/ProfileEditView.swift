import AVFoundation
import ImageIO
import PhotosUI
import SwiftUI
import UIKit

struct ProfileEditView: View {
    @Environment(AppSession.self) private var session
    @FocusState private var isEditingNickname: Bool

    @State private var originalNickname = ""
    @State private var nickname = ""
    @State private var photoChange = ProfilePhotoChange.unchanged
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var showsPhotoActions = false
    @State private var showsPhotoLibrary = false
    @State private var showsCamera = false
    @State private var isLoadingPhoto = false
    @State private var errorMessage: String?
    @State private var saveToastID: UUID?

    private let nicknameLimit = LocalProfile.nicknameLimit

    private var cleanNickname: String { nickname.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var hasEdits: Bool { cleanNickname != originalNickname || photoChange != .unchanged }
    private var canSave: Bool {
        hasEdits && !isLoadingPhoto && LocalProfile.isValid(nickname: nickname)
    }

    private var originalPhotoExists: Bool {
        session.profile?.photoData != nil
    }

    private var showsCurrentPhoto: Bool {
        switch photoChange {
        case .unchanged: originalPhotoExists
        case .replace: true
        case .remove: false
        }
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    photoButton
                        .padding(.top, isEditingNickname ? 48 : min(128, geometry.size.height * 0.18))

                    nicknameField
                        .padding(.top, isEditingNickname ? 10 : 32)

                    saveButton
                        .padding(.top, isEditingNickname ? 28 : 72)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 22)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .overlay(alignment: .top) {
                if saveToastID != nil {
                    Label("수정사항이 저장되었어요", systemImage: "checkmark")
                        .font(JourneyFont.body)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)
                        .background {
                            Capsule()
                                .fill(Color(white: 33.0 / 255))
                                .shadow(color: .black.opacity(0.2), radius: 8, y: 5)
                        }
                        .padding(.top, 30)
                        .allowsHitTesting(false)
                }
            }
        }
        .profileScreen("프로필 설정")
        .onAppear(perform: loadProfile)
        .confirmationDialog("사진 변경", isPresented: $showsPhotoActions, titleVisibility: .hidden) {
            Button("앨범에서 선택") { showsPhotoLibrary = true }
            Button("사진 촬영") { Task { await openCamera() } }
            if showsCurrentPhoto {
                Button("현재 사진 삭제", role: .destructive) {
                    photoChange = originalPhotoExists ? .remove : .unchanged
                }
            }
            Button("취소", role: .cancel) {}
        }
        .photosPicker(isPresented: $showsPhotoLibrary, selection: $selectedPhoto, matching: .images)
        .task(id: selectedPhoto) { await importSelectedPhoto() }
        .fullScreenCover(isPresented: $showsCamera) {
            ProfileCamera { image in
                showsCamera = false
                if let image, let data = image.jpegData(compressionQuality: 0.9) {
                    setPhoto(data)
                }
            }
            .ignoresSafeArea()
        }
        .alert("프로필 설정", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("확인", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
        .task(id: saveToastID) {
            guard saveToastID != nil else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { saveToastID = nil }
        }
    }

    private var photoButton: some View {
        Button {
            isEditingNickname = false
            showsPhotoActions = true
        } label: {
            VStack(spacing: 10) {
                avatar
                    .frame(width: 115, height: 115)
                    .clipShape(Circle())
                    .overlay(alignment: .bottomTrailing) {
                        ZStack {
                            Image("ProfileCameraBadge").resizable().frame(width: 33, height: 34)
                            Image("ProfileCamera").resizable().frame(width: 17.44, height: 13)
                        }
                        .accessibilityHidden(true)
                    }
                Text("사진 변경").font(JourneyFont.labelBold)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("프로필 사진 변경")
        .disabled(isLoadingPhoto)
    }

    @ViewBuilder
    private var avatar: some View {
        switch photoChange {
        case .replace(let data):
            photo(data)
        case .remove:
            defaultAvatar
        case .unchanged:
            if let data = session.profile?.photoData {
                photo(data)
            } else {
                defaultAvatar
            }
        }
    }

    @ViewBuilder
    private func photo(_ data: Data) -> some View {
        if let image = UIImage(data: data) {
            Image(uiImage: image).resizable().scaledToFill()
        } else {
            defaultAvatar
        }
    }

    private var defaultAvatar: some View {
        Circle()
            .fill(.white.opacity(0.7))
            .overlay {
                Image(systemName: "person.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(ProfileStyle.secondary)
            }
    }

    private var nicknameField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("닉네임").font(JourneyFont.bodyBold)

            TextField("닉네임", text: Binding(
                get: { nickname },
                set: { nickname = String($0.prefix(nicknameLimit)) }
            ))
            .font(JourneyFont.body)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.done)
            .onSubmit { isEditingNickname = false }
            .focused($isEditingNickname)
            .padding(.horizontal, 17)
            .padding(.vertical, 9)
            .frame(minHeight: 46)
            .background(.white, in: RoundedRectangle(cornerRadius: 10))
            .accessibilityIdentifier("profile.nickname")

            Text("\(nickname.count)/\(nicknameLimit)")
                .font(JourneyFont.caption)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var saveButton: some View {
        Button {
            save()
        } label: {
            Text("저장하기")
                .font(JourneyFont.bodyBold)
                .foregroundStyle(.white)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(canSave ? Color(white: 19.0 / 255) : Color(white: 182.0 / 255), in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!canSave)
        .accessibilityIdentifier("profile.save")
    }

    private func loadProfile() {
        originalNickname = session.profile?.nickname ?? ""
        nickname = originalNickname
        photoChange = .unchanged
    }

    private func save() {
        guard canSave else { return }
        isEditingNickname = false
        do {
            try session.saveProfile(nickname: nickname, photoChange: photoChange)
            loadProfile()
            saveToastID = UUID()
        } catch {
            errorMessage = "프로필을 저장하지 못했어요. 다시 시도해 주세요."
        }
    }

    private func importSelectedPhoto() async {
        guard let item = selectedPhoto else { return }
        isLoadingPhoto = true
        defer {
            isLoadingPhoto = false
            if selectedPhoto == item { selectedPhoto = nil }
        }
        do {
            let data = try await item.loadTransferable(type: Data.self)
            guard !Task.isCancelled, selectedPhoto == item else { return }
            guard let data else {
                errorMessage = "사진을 불러오지 못했어요."
                return
            }
            setPhoto(data)
        } catch {
            if !Task.isCancelled { errorMessage = "사진을 불러오지 못했어요." }
        }
    }

    private func setPhoto(_ data: Data) {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 720
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let jpeg = UIImage(cgImage: thumbnail).jpegData(compressionQuality: 0.85) else {
            errorMessage = "사진을 불러오지 못했어요."
            return
        }
        photoChange = .replace(jpeg)
    }

    private func openCamera() async {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            errorMessage = "이 기기에서는 카메라를 사용할 수 없어요."
            return
        }
        let authorized: Bool
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: authorized = true
        case .notDetermined: authorized = await AVCaptureDevice.requestAccess(for: .video)
        default: authorized = false
        }
        if authorized { showsCamera = true }
        else { errorMessage = "iPhone 설정에서 RunMate의 카메라 접근을 허용해 주세요." }
    }
}

private struct ProfileCamera: UIViewControllerRepresentable {
    let onFinish: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onFinish: (UIImage?) -> Void

        init(onFinish: @escaping (UIImage?) -> Void) { self.onFinish = onFinish }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { onFinish(nil) }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            onFinish(info[.originalImage] as? UIImage)
        }
    }
}
