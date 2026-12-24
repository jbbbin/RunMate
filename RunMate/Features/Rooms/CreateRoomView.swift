import SwiftUI
import UIKit

struct CreateRoomView: View {
    @Environment(RoomStore.self) private var rooms
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isNameFocused: Bool

    @State private var name = ""
    @State private var inviteCode = ""
    @State private var step = Step.naming
    @State private var errorMessage: String?
    @State private var didCopyCode = false
    @State private var isWorking = false

    private let nameLimit = 12

    private enum Step {
        case naming
        case completed
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canCreate: Bool {
        !isWorking && !trimmedName.isEmpty && trimmedName.count <= nameLimit
    }

    var body: some View {
        ZStack {
            JourneyBackground(imageName: "SEOUL", dimmed: true)

            RoomFlowLayout(isEditing: isNameFocused) {
                if step == .naming {
                    namingControls
                } else {
                    completedControls
                }
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar { roomFlowBackButton }
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .onChange(of: name) { _, newValue in
            if newValue.count > nameLimit {
                name = String(newValue.prefix(nameLimit))
            }
        }
        .alert("방을 만들 수 없어요", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("확인", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var namingControls: some View {
        VStack(spacing: 0) {
            RoomFlowTextField(text: $name, prompt: "방 이름을 입력해주세요", keyboardType: .default)
                .focused($isNameFocused)
                .submitLabel(.done)
                .onSubmit { createRoom() }
                .accessibilityIdentifier("rooms.name")

            Text("\(name.count)/\(nameLimit)")
                .font(.custom("Pretendard-Regular", size: 12))
                .foregroundStyle(.white.opacity(0.7))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, 5)
                .padding(.trailing, 11)

            RoomFlowPrimaryButton(title: "방 만들기", isEnabled: canCreate, isWorking: isWorking, action: createRoom)
                .padding(.top, 16)
                .accessibilityIdentifier("rooms.save")
        }
    }

    private var completedControls: some View {
        VStack(spacing: 0) {
            Button {
                UIPasteboard.general.string = inviteCode
                didCopyCode = true
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 20)
                        .fill(Color.white.opacity(0.2))

                    Text(inviteCode)
                        .font(.custom("Pretendard-Regular", size: 32))
                        .foregroundStyle(.white)
                        .monospacedDigit()

                    Image(systemName: didCopyCode ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.trailing, 22)
                }
                .frame(height: 62)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("초대 코드 \(inviteCode) 복사")

            Text(didCopyCode ? "초대 코드를 복사했어요" : "코드를 복사해서 친구를 초대하세요")
                .font(.custom("Pretendard-Regular", size: 12))
                .foregroundStyle(.white.opacity(0.75))
                .padding(.top, 7)

            RoomFlowPrimaryButton(title: "확인", isEnabled: true) { dismiss() }
                .padding(.top, 19)
        }
    }

    @ToolbarContentBuilder
    private var roomFlowBackButton: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .tint(.white.opacity(0.62))
            .accessibilityLabel("뒤로")
        }
        ToolbarItem(placement: .principal) {
            Text(step == .naming ? "방 생성" : "방 생성 완료")
                .font(.custom("Pretendard-Bold", size: 24))
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private func createRoom() {
        guard canCreate else { return }
        isWorking = true
        isNameFocused = false
        Task {
            defer { isWorking = false }
            do {
                inviteCode = try await rooms.createGroup(name: trimmedName).inviteCode ?? ""
                withAnimation(.easeInOut(duration: 0.2)) {
                    step = .completed
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

/// 방 만들기와 방 입장 화면의 뼈대. 입력하는 동안에는 여백과 캐릭터를 줄여서 버튼이 키보드 바로 위에 보이게 합니다.
struct RoomFlowLayout<Controls: View>: View {
    let isEditing: Bool
    @ViewBuilder let controls: Controls

    @Environment(\.mainTabBarHeight) private var tabBarHeight

    var body: some View {
        VStack(spacing: 0) {
            // 자리가 모자라면 위쪽 여백이 먼저, 그다음 캐릭터가 줄어듭니다.
            Spacer(minLength: 0)
                .frame(maxHeight: 142)
                .layoutPriority(1)
            RoomFlowCharacters()
                .layoutPriority(2)
            Spacer().frame(height: isEditing ? 24 : 43)
            controls
            Spacer(minLength: isEditing ? 16 : max(76, tabBarHeight + 16))
        }
        .padding(.horizontal, 26)
    }
}

struct RoomFlowCharacters: View {
    var body: some View {
        Image("RoomCreationCharacters")
            .resizable()
            .scaledToFit()
            .frame(maxWidth: 301)
            .frame(maxHeight: 192, alignment: .bottom)
            .accessibilityLabel("함께 달리는 두 캐릭터")
    }
}

struct RoomFlowTextField: View {
    @Binding var text: String
    let prompt: String
    let keyboardType: UIKeyboardType

    var body: some View {
        TextField("", text: $text, prompt: Text(prompt).foregroundStyle(.white.opacity(0.7)))
            .font(JourneyFont.body)
            .foregroundStyle(.white)
            .keyboardType(keyboardType)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .padding(.horizontal, 22)
            .frame(height: 62)
            .background(Color.white.opacity(0.2), in: RoundedRectangle(cornerRadius: 20))
            .overlay {
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(.white.opacity(0.08), lineWidth: 1)
            }
    }
}

struct RoomFlowPrimaryButton: View {
    let title: String
    let isEnabled: Bool
    /// 서버의 답을 기다리는 동안 글자 대신 돌아가는 표시를 보여 줍니다.
    var isWorking = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.custom("Pretendard-Bold", size: 20))
                .foregroundStyle(isEnabled ? Color.black : Color.white.opacity(0.85))
                .opacity(isWorking ? 0 : 1)
                .overlay { if isWorking { ProgressView().tint(.white) } }
                .frame(maxWidth: .infinity)
                .frame(height: 51)
                .background(isEnabled ? Color.white : Color.white.opacity(0.2), in: Capsule())
                .overlay {
                    Capsule().strokeBorder(.white.opacity(isEnabled ? 0 : 0.1), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .padding(.horizontal, 11)
    }
}
