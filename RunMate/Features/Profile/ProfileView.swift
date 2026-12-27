import SwiftUI

enum ProfileRoute: Hashable {
    case settings
    case edit
    case notifications
    case sharingConsent
    case deleteAccount
    case privacyPolicy
    case termsOfService
}

struct ProfileView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                section("계정") {
                    NavigationLink(value: ProfileRoute.edit) {
                        row("프로필 설정", subtitle: "내 정보를 관리해요", icon: "ProfilePerson", size: CGSize(width: 27, height: 26))
                    }
                    NavigationLink(value: ProfileRoute.deleteAccount) {
                        row("계정 삭제", subtitle: "계정과 모든 기록을 지워요", symbol: "trash")
                    }
                    .accessibilityIdentifier("profile.deleteAccount.open")
                }

                section("앱 설정") {
                    NavigationLink(value: ProfileRoute.notifications) {
                        row("알림 설정", subtitle: "러닝 소식과 친구 알림을 설정해요", icon: "ProfileBell", size: CGSize(width: 18.79, height: 20.56))
                    }
                }

                section("서비스 정보") {
                    NavigationLink(value: ProfileRoute.sharingConsent) {
                        row("기록 공유 동의", subtitle: "친구에게 보이는 정보를 확인해요", symbol: "person.2")
                    }
                    .accessibilityIdentifier("profile.sharingConsent.open")
                    NavigationLink(value: ProfileRoute.privacyPolicy) {
                        row("개인정보 처리방침", subtitle: "개인정보 처리 기준을 확인해요", icon: "ProfileShield", size: CGSize(width: 16.34, height: 19.72))
                    }
                    NavigationLink(value: ProfileRoute.termsOfService) {
                        row("서비스 이용약관", subtitle: "서비스 이용 규정을 확인해요", icon: "ProfileDocument", size: CGSize(width: 16.79, height: 20.95))
                    }
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .profileScreen("설정")
    }

    private func section<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(ProfileStyle.sectionTitle)
                .accessibilityAddTraits(.isHeader)
            rows()
        }
    }

    private func row(_ title: String, subtitle: String, icon: String, size: CGSize) -> some View {
        row(title, subtitle: subtitle) {
            Image(icon).resizable().frame(width: size.width, height: size.height)
        }
    }

    private func row(_ title: String, subtitle: String, symbol: String) -> some View {
        row(title, subtitle: subtitle) {
            Image(systemName: symbol).font(.system(size: 19, weight: .medium))
        }
    }

    private func row<Icon: View>(_ title: String, subtitle: String, @ViewBuilder icon: () -> Icon) -> some View {
        HStack(spacing: 14) {
            icon()
                .frame(width: 55, height: 55)
                .background(Color(white: 229.0 / 255), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(JourneyFont.bodyBold)
                Text(subtitle).font(JourneyFont.caption).foregroundStyle(ProfileStyle.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image("ProfileChevron")
                .resizable()
                .frame(width: 11.69, height: 16.96)
                .flipsForRightToLeftLayoutDirection(true)
                .accessibilityHidden(true)
        }
        .padding(.leading, 18)
        .padding(.trailing, 26)
        .padding(.vertical, 8)
        .profileCard()
        .accessibilityElement(children: .combine)
    }
}

enum ProfileStyle {
    static let background = Color(red: 224.0 / 255, green: 225.0 / 255, blue: 232.0 / 255)
    static let secondary = Color(white: 82.0 / 255)
    static let sectionTitle = Font.custom("Pretendard-Bold", size: 20, relativeTo: .title3)
    static let documentTitle = Font.custom("Pretendard-Bold", size: 24, relativeTo: .title2)
}

extension View {
    @ViewBuilder
    func profileScreen(_ title: String) -> some View {
        let screen = self
            .background(ProfileStyle.background.ignoresSafeArea())
            .foregroundStyle(.black)
            .tint(.black)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .toolbarBackground(.hidden, for: .navigationBar)
            .lightScreen()
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title)
                        .font(ProfileStyle.documentTitle)
                        .accessibilityAddTraits(.isHeader)
                }
            }

        if #available(iOS 26.0, *) {
            screen.scrollEdgeEffectHidden(for: .top)
        } else {
            screen
        }
    }

    func profileCard() -> some View {
        let shape = RoundedRectangle(cornerRadius: 18)
        return background(.white, in: shape)
            .overlay { shape.strokeBorder(Color(white: 221.0 / 255), lineWidth: 1) }
            .contentShape(shape)
    }
}
