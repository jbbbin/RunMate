import SwiftUI
import UIKit

/// 방 종류별 정책은 진입 화면이 정합니다. 개인 방의 코드·나가기 정책은 아직 정해지지 않았습니다.
struct RoomSettingsView: View {
    @Environment(RoomStore.self) private var rooms: RoomStore?
    @FocusState private var isNameFocused: Bool

    let room: JourneyRoom
    let inviteCode: String?
    let showsInviteCode: Bool
    let showsLeaveButton: Bool

    // SwiftUI Preview에서만 초기 편집·Alert 상태를 재현합니다.
    private let initiallyEditingName: Bool
    private let initiallyShowingLeaveAlert: Bool

    @State private var isEditingName = false
    @State private var nameInput = ""
    @State private var didCopyCode = false
    @State private var showsLeaveConfirmation = false
    @State private var feedbackMessage: String?
    @State private var isWorking = false

    private enum Layout {
        static let horizontalInset: CGFloat = 35
        static let fieldHeight: CGFloat = 52
        static let labelInset: CGFloat = 10
        static let labelToField: CGFloat = 7
        static let fieldToNextLabel: CGFloat = 26
    }

    init(
        room: JourneyRoom,
        inviteCode: String?,
        showsInviteCode: Bool,
        showsLeaveButton: Bool,
        initiallyEditingName: Bool = false,
        initiallyShowingLeaveAlert: Bool = false
    ) {
        self.room = room
        self.inviteCode = inviteCode
        self.showsInviteCode = showsInviteCode
        self.showsLeaveButton = showsLeaveButton
        self.initiallyEditingName = initiallyEditingName
        self.initiallyShowingLeaveAlert = initiallyShowingLeaveAlert
    }

    private var currentRoom: JourneyRoom {
        rooms?.rooms.first(where: { $0.id == room.id }) ?? room
    }

    private var availableInviteCode: String? {
        guard let inviteCode, !inviteCode.isEmpty else { return nil }
        return inviteCode
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                if showsInviteCode {
                    settingLabel("방 코드")
                    inviteCodeField
                        .padding(.bottom, Layout.fieldToNextLabel)
                }

                settingLabel("방 이름")
                roomNameField

                if room.kind == .group {
                    NavigationLink {
                        RoomSafetyView(roomID: room.id)
                    } label: {
                        HStack {
                            Text("신고·차단").font(JourneyFont.body)
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold))
                        }
                        .foregroundStyle(.black)
                        .padding(.horizontal, 22)
                        .frame(height: Layout.fieldHeight)
                        .background(.white, in: Capsule())
                        .overlay { Capsule().strokeBorder(Color(white: 211 / 255), lineWidth: 1) }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, Layout.fieldToNextLabel)
                    .accessibilityIdentifier("roomSettings.safety")
                }
            }
            .padding(.horizontal, Layout.horizontalInset)
            .padding(.top, 32)

            Spacer(minLength: 24)

            if showsLeaveButton {
                Button {
                    isNameFocused = false
                    showsLeaveConfirmation = true
                } label: {
                    Text("방 나가기")
                        .font(.custom("Pretendard-SemiBold", size: 20))
                        .foregroundStyle(.white)
                        .opacity(isWorking ? 0 : 1)
                        .overlay { if isWorking { ProgressView().tint(.white) } }
                        .frame(maxWidth: .infinity)
                        .frame(height: Layout.fieldHeight)
                        .background(Color(red: 1, green: 0, blue: 0), in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(isWorking)
                .padding(.horizontal, 36)
                .padding(.bottom, 25)
                .accessibilityIdentifier("roomSettings.leave")
                .alert("정말로 방을 나가시겠습니까?", isPresented: $showsLeaveConfirmation) {
                    Button("아니요") {}
                        .keyboardShortcut(.defaultAction)
                    Button("네", role: .destructive) { leaveRoom() }
                    Button("취소", role: .cancel) {}
                }
                // 색을 정하면 파란 "아니요" 버튼의 글자까지 물들어 묻히므로, 알림창은 시스템 색을 그대로 씁니다.
                .tint(nil)
            }
        }
        // 키보드가 나타나도 하단 버튼은 기존 화면 위치에 남아 키보드 뒤로 가립니다.
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 224 / 255, green: 225 / 255, blue: 232 / 255).ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.light, for: .navigationBar)
        .lightScreen()
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("설정")
                    .font(.custom("Pretendard-SemiBold", size: 24))
                    .foregroundStyle(.black)
                    .accessibilityAddTraits(.isHeader)
            }
        }
        .tint(.black)
        .onAppear {
            if initiallyEditingName { beginEditingName() }
            if initiallyShowingLeaveAlert { showsLeaveConfirmation = true }
        }
        .onChange(of: nameInput) { _, newValue in
            if newValue.count > 12 { nameInput = String(newValue.prefix(12)) }
        }
        .alert("설정을 완료할 수 없어요", isPresented: Binding(
            get: { feedbackMessage != nil },
            set: { if !$0 { feedbackMessage = nil } }
        )) {
            Button("확인", role: .cancel) { feedbackMessage = nil }
        } message: {
            Text(feedbackMessage ?? "")
        }
    }

    private func settingLabel(_ title: String) -> some View {
        Text(title)
            .font(.custom("Pretendard-Regular", size: 16))
            .foregroundStyle(.black)
            .padding(.leading, Layout.labelInset)
            .padding(.bottom, Layout.labelToField)
    }

    private var inviteCodeField: some View {
        Button(action: copyInviteCode) {
            ZStack {
                Text(availableInviteCode ?? "코드 미연동")
                    .font(.custom("Pretendard-SemiBold", size: 20))
                    .foregroundStyle(availableInviteCode == nil
                                     ? Color.gray : Color(red: 0, green: 45 / 255, blue: 233 / 255))
                    .monospacedDigit()

                Image(systemName: didCopyCode ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(availableInviteCode == nil ? Color.gray : .black)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 17)
            }
            .frame(height: Layout.fieldHeight)
            .frame(maxWidth: .infinity)
            .background(.white, in: Capsule())
            .overlay { Capsule().strokeBorder(Color(white: 211 / 255), lineWidth: 1) }
        }
        .buttonStyle(.plain)
        .disabled(availableInviteCode == nil)
        .accessibilityLabel(availableInviteCode == nil ? "초대 코드 미연동" : "초대 코드 복사")
        .accessibilityValue(didCopyCode ? "복사 완료" : (availableInviteCode ?? ""))
        .accessibilityIdentifier("roomSettings.inviteCode")
    }

    private var roomNameField: some View {
        ZStack {
            if isEditingName {
                TextField("방 이름", text: $nameInput)
                    .font(.custom("Pretendard-SemiBold", size: 20))
                    .foregroundStyle(.black)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 48)
                    .focused($isNameFocused)
                    .submitLabel(.done)
                    .onSubmit(saveName)
                    .accessibilityIdentifier("roomSettings.nameInput")
            } else {
                Text(currentRoom.name)
                    .font(.custom("Pretendard-SemiBold", size: 20))
                    .foregroundStyle(.black)
                    .lineLimit(1)
                    .padding(.horizontal, 48)
                    .accessibilityIdentifier("roomSettings.name")
            }

            if !isEditingName {
                Button(action: beginEditingName) {
                    Image(systemName: "pencil")
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(.black)
                        .frame(width: 48, height: Layout.fieldHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityLabel("방 이름 수정")
                .accessibilityIdentifier("roomSettings.editName")
            }
        }
        .frame(height: Layout.fieldHeight)
        .frame(maxWidth: .infinity)
        .background(.white, in: Capsule())
        .overlay { Capsule().strokeBorder(Color(white: 211 / 255), lineWidth: 1) }
    }

    private func copyInviteCode() {
        guard let code = availableInviteCode else { return }
        UIPasteboard.general.string = code
        didCopyCode = UIPasteboard.general.string == code
        if !didCopyCode { feedbackMessage = "초대 코드를 복사하지 못했어요." }
    }

    private func beginEditingName() {
        nameInput = currentRoom.name
        isEditingName = true
        Task { @MainActor in
            await Task.yield()
            isNameFocused = true
        }
    }

    private func saveName() {
        let trimmed = nameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 12 else {
            feedbackMessage = RoomValidationError.invalidName.localizedDescription
            return
        }
        guard let rooms else {
            feedbackMessage = "방 이름 수정 기능이 연결되지 않았어요."
            return
        }
        guard !isWorking else { return }
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                try await rooms.renameRoom(room.id, to: trimmed)
                isNameFocused = false
                isEditingName = false
            } catch {
                feedbackMessage = error.localizedDescription
            }
        }
    }

    /// 나가는 데 성공하면 방이 목록에서 사라지고, `RoomsView`가 방 화면과 이 화면을 함께 닫습니다.
    private func leaveRoom() {
        guard let rooms, !isWorking else { return }
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                try await rooms.leaveGroup(room.id)
            } catch {
                feedbackMessage = error.localizedDescription
            }
        }
    }
}

@MainActor
private func roomSettingsPreview(
    inviteCode: String?,
    initiallyEditingName: Bool = false,
    initiallyShowingLeaveAlert: Bool = false
) -> some View {
    let defaults = UserDefaults(suiteName: "RunMate.RoomSettingsPreview.\(UUID().uuidString)")!
    let rooms = RoomStore(defaults: defaults)
    let room = try! JourneyRoom(
        id: "settings-preview", name: "시시비비", kind: .group, ownerID: RoomStore.selfID,
        members: [RoomMember(id: RoomStore.selfID, nickname: "나")]
    )
    return NavigationStack {
        RoomSettingsView(
            room: room, inviteCode: inviteCode,
            showsInviteCode: true, showsLeaveButton: true,
            initiallyEditingName: initiallyEditingName,
            initiallyShowingLeaveAlert: initiallyShowingLeaveAlert
        )
    }
    .environment(rooms)
}

#Preview("기본 · 초대 코드 있음") { roomSettingsPreview(inviteCode: "394823") }
#Preview("초대 코드 미연동") { roomSettingsPreview(inviteCode: nil) }
#Preview("방 이름 편집") { roomSettingsPreview(inviteCode: "394823", initiallyEditingName: true) }
#Preview("방 나가기 확인") { roomSettingsPreview(inviteCode: "394823", initiallyShowingLeaveAlert: true) }
