import AVFoundation
import ImageIO
import PhotosUI
import SwiftUI
import UIKit

extension View {
    /// 앨범에서 선택, 사진 촬영, 현재 사진 삭제를 고르는 메뉴. 닉네임 설정과 프로필 수정이 함께 씁니다.
    /// 고른 사진은 `photoChange`에만 담기고, 저장은 화면이 직접 합니다.
    func profilePhotoPicker(
        isPresented: Binding<Bool>,
        photoChange: Binding<ProfilePhotoChange>,
        isLoading: Binding<Bool>,
        errorMessage: Binding<String?>,
        hasSavedPhoto: Bool
    ) -> some View {
        modifier(ProfilePhotoPicker(
            isPresented: isPresented,
            photoChange: photoChange,
            isLoading: isLoading,
            errorMessage: errorMessage,
            hasSavedPhoto: hasSavedPhoto
        ))
    }
}

private struct ProfilePhotoPicker: ViewModifier {
    @Binding var isPresented: Bool
    @Binding var photoChange: ProfilePhotoChange
    @Binding var isLoading: Bool
    @Binding var errorMessage: String?
    let hasSavedPhoto: Bool

    @State private var selectedPhoto: PhotosPickerItem?
    @State private var showsPhotoLibrary = false
    @State private var showsCamera = false

    private var showsCurrentPhoto: Bool {
        switch photoChange {
        case .unchanged: hasSavedPhoto
        case .replace: true
        case .remove: false
        }
    }

    func body(content: Content) -> some View {
        content
            .confirmationDialog("사진 변경", isPresented: $isPresented, titleVisibility: .hidden) {
                Button("앨범에서 선택") { showsPhotoLibrary = true }
                Button("사진 촬영") { Task { await openCamera() } }
                if showsCurrentPhoto {
                    Button("현재 사진 삭제", role: .destructive) {
                        photoChange = hasSavedPhoto ? .remove : .unchanged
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
    }

    private func importSelectedPhoto() async {
        guard let item = selectedPhoto else { return }
        isLoading = true
        defer {
            isLoading = false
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
