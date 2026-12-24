import SwiftUI
import UIKit

struct JoinRoomView: View {
    @Environment(RoomStore.self) private var rooms
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isCodeFocused: Bool

    @State private var code = ""
    @State private var errorMessage: String?

    @State private var isWorking = false

    private var canJoin: Bool { !isWorking && InviteCode.isValid(code) }

    var body: some View {
        ZStack {
            JourneyBackground(imageName: "SEOUL", dimmed: true)

            VStack(spacing: 0) {
                Spacer().frame(height: 142)
                RoomFlowCharacters()
                Spacer().frame(height: 43)

                RoomFlowTextField(text: $code, prompt: "방 코드를 입력해주세요", keyboardType: .numberPad)
                    .focused($isCodeFocused)
                    .accessibilityIdentifier("rooms.join.code")

                Text("\(code.count)/\(InviteCode.length)")
                    .font(.custom("Pretendard-Regular", size: 12))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.top, 5)
                    .padding(.trailing, 11)

                RoomFlowPrimaryButton(title: "방 들어가기", isEnabled: canJoin, isWorking: isWorking, action: joinRoom)
                    .padding(.top, 16)
                    .accessibilityIdentifier("rooms.join.submit")

                Spacer(minLength: 76)
            }
            .padding(.horizontal, 26)
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: {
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
                Text("방 입장")
                    .font(.custom("Pretendard-Bold", size: 24))
                    .foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)
            }
        }
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .onChange(of: code) { _, newValue in
            code = InviteCode.normalize(newValue)
        }
        .alert("방에 들어갈 수 없어요", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("확인", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func joinRoom() {
        guard canJoin else { return }
        isWorking = true
        isCodeFocused = false
        Task {
            defer { isWorking = false }
            do {
                try await rooms.joinGroup(inviteCode: code)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
