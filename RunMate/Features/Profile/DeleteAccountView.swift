import SwiftUI

/// 계정과 데이터를 지우는 화면. 다 지우면 앱이 처음 켠 화면으로 돌아갑니다.
struct DeleteAccountView: View {
    @Environment(AppSession.self) private var session
    @Environment(RoomStore.self) private var rooms
    @State private var showsConfirmation = false
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                BulletCard(title: "지워지는 것", items: [
                    "닉네임과 프로필 사진",
                    "이 iPhone과 서버에 저장된 모든 러닝 기록",
                    "참여 중인 친구 방 (모든 방에서 나가요)",
                    "게스트 계정"
                ])
                BulletCard(title: "남는 것", items: [
                    "친구 방에 더한 거리는 이름 없이 남아요. 친구들의 여정이 뒤로 가지 않게 하기 위해서예요",
                    "건강 앱에 저장된 운동은 건강 앱에서 직접 지울 수 있어요"
                ])
                Text("지운 뒤에는 되돌릴 수 없어요.")
                    .font(JourneyFont.bodyBold)
                    .padding(.horizontal, 4)

                Button { showsConfirmation = true } label: {
                    Text("계정 삭제하기")
                        .font(JourneyFont.bodyBold)
                        .foregroundStyle(.white)
                        .opacity(session.isDeletingAccount ? 0 : 1)
                        .overlay { if session.isDeletingAccount { ProgressView().tint(.white) } }
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Color(red: 1, green: 0, blue: 0), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(session.isDeletingAccount)
                .padding(.top, 12)
                .accessibilityLabel(session.isDeletingAccount ? "계정을 지우는 중" : "계정 삭제하기")
                .accessibilityIdentifier("profile.deleteAccount")
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .profileScreen("계정 삭제")
        .navigationBarBackButtonHidden(session.isDeletingAccount)
        .alert("계정을 삭제할까요?", isPresented: $showsConfirmation) {
            Button("삭제", role: .destructive, action: deleteAccount)
            Button("취소", role: .cancel) {}
        } message: {
            Text("모든 기록이 지워지고 되돌릴 수 없어요.")
        }
        .alert("계정을 삭제하지 못했어요", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("확인", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func deleteAccount() {
        Task {
            do {
                try await session.deleteAccount(rooms: rooms)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

/// 제목과 점 목록을 담은 흰 카드.
struct BulletCard: View {
    let title: String
    let items: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(JourneyFont.bodyBold).accessibilityAddTraits(.isHeader)
            ForEach(items, id: \.self) { item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("•").accessibilityHidden(true)
                    Text(item).fixedSize(horizontal: false, vertical: true)
                }
                .font(JourneyFont.label)
                .foregroundStyle(ProfileStyle.secondary)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .profileCard()
    }
}
