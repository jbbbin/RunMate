import SwiftUI
import UIKit

/// 온보딩 다음에 한 번 보이는 화면. 프로필이 저장되면 `RunMateApp`이 메인 화면으로 넘깁니다.
struct NicknameSetupView: View {
    @Environment(AppSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isEditingNickname: Bool

    @State private var nickname = ""
    @State private var photoChange = ProfilePhotoChange.unchanged
    @State private var showsPhotoActions = false
    @State private var isLoadingPhoto = false
    @State private var errorMessage: String?

    private static let fieldID = "nickname"

    private var canStart: Bool { !isLoadingPhoto && LocalProfile.isValid(nickname: nickname) }

    private var photo: UIImage? {
        guard case .replace(let data) = photoChange else { return nil }
        return UIImage(data: data)
    }

    var body: some View {
        GeometryReader { geometry in
            // 피그마 화면(안전 영역 높이 778)의 간격을 기기 높이에 맞춥니다.
            let scale = geometry.size.height / 778

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        header
                            .padding(.top, 36)

                        // 키보드가 올라오면 입력칸이 가려지지 않도록 간격을 줄입니다.
                        photoButton
                            .padding(.top, isEditingNickname ? 67 : 134 * scale)

                        nicknameField
                            .id(Self.fieldID)
                            .padding(.top, isEditingNickname ? 24 : 71 * scale)

                        // 입력하는 동안 시작 버튼은 키보드 뒤에 있고, 스크롤하면 나옵니다.
                        Spacer(minLength: isEditingNickname ? 80 : 24)

                        startButton
                            .padding(.bottom, 33)
                    }
                    .padding(.horizontal, 20)
                    .frame(minHeight: geometry.size.height)
                    .contentShape(Rectangle())
                    .onTapGesture { isEditingNickname = false }
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: isEditingNickname)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
                // 작은 화면이나 큰 글자에서는 키보드가 입력칸 아래쪽을 가려서, 글자 수까지 보이게 올립니다.
                .onChange(of: geometry.size.height) {
                    if isEditingNickname { proxy.scrollTo(Self.fieldID) }
                }
            }
        }
        .background(OnboardingPalette.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .profilePhotoPicker(
            isPresented: $showsPhotoActions,
            photoChange: $photoChange,
            isLoading: $isLoadingPhoto,
            errorMessage: $errorMessage,
            hasSavedPhoto: false
        )
        .alert("닉네임 설정", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("확인", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("닉네임 설정")
                .font(.custom("Pretendard-Bold", size: 24, relativeTo: .title2))
                .accessibilityAddTraits(.isHeader)
            Text("함께 달리는 친구들에게 보여질 프로필을 설정해 주세요")
                .font(JourneyFont.label)
        }
        .foregroundStyle(.white)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var photoButton: some View {
        Button {
            isEditingNickname = false
            showsPhotoActions = true
        } label: {
            VStack(spacing: 15) {
                avatar
                    .frame(width: 151, height: 151)
                    .clipShape(Circle())
                Text(photo == nil ? "프로필 사진 추가" : "프로필 사진 변경")
                    .font(JourneyFont.label)
                    .foregroundStyle(OnboardingPalette.lime)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isLoadingPhoto)
        .accessibilityIdentifier("nickname.photo")
    }

    @ViewBuilder
    private var avatar: some View {
        if let photo {
            Image(uiImage: photo).resizable().scaledToFill()
        } else {
            Circle()
                .fill(Color(white: 65.0 / 255))
                .overlay { Image("NicknamePerson") }
        }
    }

    private var nicknameField: some View {
        VStack(alignment: .trailing, spacing: 7) {
            TextField(
                "닉네임",
                text: $nickname,
                prompt: Text("닉네임을 입력해주세요")
                    .foregroundStyle(Color(red: 191.0 / 255, green: 203.0 / 255, blue: 207.0 / 255))
            )
            .font(JourneyFont.body)
            .foregroundStyle(.white)
            .tint(OnboardingPalette.lime)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.done)
            .onSubmit { isEditingNickname = false }
            .focused($isEditingNickname)
            .limitsNickname($nickname, isEditing: isEditingNickname)
            .padding(.horizontal, 21)
            .padding(.vertical, 12)
            .frame(minHeight: 62)
            .background {
                GlassFill(
                    shape: RoundedRectangle(cornerRadius: 20),
                    color: Color(white: 217.0 / 255).opacity(0.2),
                    borderOpacity: 0.25
                )
            }
            // 글자 주변 여백을 눌러도 입력할 수 있게 합니다.
            .contentShape(Rectangle())
            .onTapGesture { isEditingNickname = true }
            .accessibilityIdentifier("nickname.field")

            Text("\(nickname.count)/\(LocalProfile.nicknameLimit)")
                .font(.custom("Pretendard-Regular", size: 12, relativeTo: .caption))
                .foregroundStyle(.white.opacity(0.7))
                .accessibilityLabel("\(LocalProfile.nicknameLimit)자 중 \(nickname.count)자 입력")
        }
    }

    private var startButton: some View {
        Button(action: start) {
            Text("시작하기")
                .font(.custom("Pretendard-Bold", size: 20, relativeTo: .title3))
                .foregroundStyle(canStart ? .black : Color(white: 228.0 / 255))
                .padding(.horizontal, 24)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 51)
                .background {
                    if canStart {
                        Capsule().fill(OnboardingPalette.lime)
                    } else {
                        GlassFill(shape: Capsule(), color: .white.opacity(0.2), borderOpacity: 0.32)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(StartButtonStyle())
        .disabled(!canStart)
        .accessibilityIdentifier("nickname.start")
    }

    private func start() {
        guard canStart else { return }
        isEditingNickname = false
        do {
            try session.saveProfile(nickname: nickname, photoChange: photoChange)
        } catch {
            errorMessage = "프로필을 저장하지 못했어요. 다시 시도해 주세요."
        }
    }
}

/// 기본 스타일은 비활성화된 버튼을 한 번 더 흐리게 만들어서, 디자인의 회색이 그대로 보이도록 따로 둡니다.
private struct StartButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// 피그마의 유리 효과. 반투명 면의 왼쪽 위는 살짝 어둡고 오른쪽 아래는 살짝 밝습니다.
private struct GlassFill<S: InsettableShape>: View {
    let shape: S
    let color: Color
    let borderOpacity: Double

    var body: some View {
        shape
            .fill(
                color
                    .shadow(.inner(color: .black.opacity(0.15), radius: 5, x: 3, y: 3))
                    .shadow(.inner(color: .white.opacity(0.05), radius: 4, x: -3, y: -3))
            )
            .overlay { shape.strokeBorder(.white.opacity(borderOpacity), lineWidth: 1) }
    }
}
