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

    @ViewBuilder
    private var settingsButton: some View {
        let button = Button(action: onSettings) {
            Image(systemName: "gearshape")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(.black)
        }
        .buttonBorderShape(.circle)
        .controlSize(.large)
        .accessibilityLabel("설정")
        .accessibilityIdentifier("running.settings")

        if #available(iOS 26.0, *) {
            button.buttonStyle(.glass)
        } else {
            button.buttonStyle(.bordered)
                .tint(.white.opacity(0.62))
        }
    }
}
