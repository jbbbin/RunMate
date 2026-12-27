import SwiftUI

/// 러닝 기록을 서버에 저장하고 친구에게 보여 주기 전에 동의를 받는 창. 친구 방을 처음 만들거나 들어갈 때 띄웁니다.
struct SharingConsentSheet: View {
    @Environment(RoomStore.self) private var rooms
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                SharingConsentDetails()
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { buttons }
            .profileScreen("기록 공유 동의")
        }
        .interactiveDismissDisabled()
        .preferredColorScheme(.light)
    }

    private var buttons: some View {
        VStack(spacing: 4) {
            Button {
                rooms.giveSharingConsent()
                dismiss()
            } label: {
                Text("동의하고 계속하기")
                    .font(JourneyFont.bodyBold)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Color(white: 19.0 / 255), in: Capsule())
                    .contentShape(Capsule())
            }
            .accessibilityIdentifier("consent.agree")

            Button { dismiss() } label: {
                Text("동의하지 않기")
                    .font(JourneyFont.body)
                    .foregroundStyle(ProfileStyle.secondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("consent.decline")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(ProfileStyle.background)
    }
}

/// 설정에서 동의 내용을 다시 보고 철회하는 화면.
struct SharingConsentSettingsView: View {
    @Environment(RoomStore.self) private var rooms

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                SharingConsentDetails()
                if rooms.hasSharingConsent {
                    Button { rooms.withdrawSharingConsent() } label: {
                        Text("동의 철회하기")
                            .font(JourneyFont.bodyBold)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(Color(white: rooms.canWithdrawSharingConsent ? 19.0 / 255 : 182.0 / 255), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(!rooms.canWithdrawSharingConsent)
                    .accessibilityIdentifier("consent.withdraw")
                }
                Text(status)
                    .font(JourneyFont.caption)
                    .foregroundStyle(ProfileStyle.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .profileScreen("기록 공유 동의")
    }

    private var status: String {
        if !rooms.hasSharingConsent {
            "지금은 동의하지 않은 상태예요. 새 기록은 이 iPhone에만 저장돼요."
        } else if rooms.canWithdrawSharingConsent {
            "철회하면 새 기록을 서버로 보내지 않아요. 이미 저장된 기록은 계정 삭제로 지울 수 있어요."
        } else {
            "친구 방에서 모두 나가면 철회할 수 있어요."
        }
    }
}

private struct SharingConsentDetails: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("친구와 거리를 모으려면 러닝 기록을 서버에 저장하고 같은 방 친구에게 보여 줘야 해요.")
                .font(JourneyFont.body)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)

            BulletCard(title: "보내는 정보", items: [
                "닉네임, 지금 달리는 중인지와 현재 거리",
                "달린 거리와 시간, 시작·종료 시각 (Apple Watch로 잰 건강 데이터의 거리 포함)",
                "프로필 사진 (친구에게는 보이지 않아요)"
            ])
            BulletCard(title: "보는 사람과 보관", items: [
                "같은 방 친구만 볼 수 있어요",
                "Google의 Firebase 서버에 계정을 삭제할 때까지 보관해요",
                "동의한 뒤에는 지금까지 달린 기록도 서버에 저장돼요"
            ])
            BulletCard(title: "보내지 않는 정보", items: ["위치, 지나간 경로, 심박수"])

            HStack(spacing: 20) {
                NavigationLink("개인정보 처리방침") { PrivacyPolicyView() }
                NavigationLink("서비스 이용약관") { TermsOfServiceView() }
            }
            .font(JourneyFont.labelBold)
            .underline()
            .padding(.horizontal, 4)

            Text("동의하지 않아도 혼자 달리는 여정은 그대로 쓸 수 있고, 기록은 이 iPhone에만 저장돼요. 만 14세 이상만 동의할 수 있어요. 동의하면 서비스 이용약관에도 동의한 것으로 봅니다.")
                .font(JourneyFont.caption)
                .foregroundStyle(ProfileStyle.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }
}
