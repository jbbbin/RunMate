import SwiftUI

/// 작은 기기나 큰 글자에서는 세로 스크롤로 전환합니다.
struct RunningDashboard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.mainTabBarHeight) private var tabBarHeight
    let room: JourneyRoom
    let onSettings: () -> Void
    let onStart: () -> Void

    var body: some View {
        GeometryReader { geometry in
            let regularHeight = geometry.size.height >= 680 && dynamicTypeSize <= .xLarge

            ScrollView {
                VStack(spacing: 0) {
                    header
                        .padding(.bottom, 22)

                    JourneyCheckpointCard(room: room, onStart: onStart)

                    Spacer(minLength: regularHeight ? 40 : 28)

                    JourneyRunner(room: room)
                }
                .padding(.horizontal, 22)
                .padding(.top, 11)
                .padding(.bottom, regularHeight ? 96 : tabBarHeight + 24)
                .frame(minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text(room.location.name)
                .font(JourneyFont.title)
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 0)

            settingsButton
        }
        .frame(minHeight: 48)
    }

    private var settingsButton: some View {
        Button(action: onSettings) {
            GlassCircleIcon(systemName: "gearshape", placement: .content)
                .foregroundStyle(.black)
        }
        .buttonStyle(.plain)
        // 아이콘이 검은색이라 유리도 밝게 둡니다.
        .environment(\.colorScheme, .light)
        .accessibilityLabel("설정")
        .accessibilityIdentifier("running.settings")
    }
}
