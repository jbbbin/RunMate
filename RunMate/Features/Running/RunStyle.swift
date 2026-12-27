import SwiftUI

/// 러닝 화면들이 함께 쓰는 글꼴.
enum RunFont {
    static func bold(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("Pretendard-Bold", size: size, relativeTo: style)
    }

    static func regular(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("Pretendard-Regular", size: size, relativeTo: style)
    }
}

/// 러닝 화면들의 배경. 여정 배경 그림 위에 장면에 맞는 덮개를 올립니다.
///
/// 장면이 바뀔 때 그림을 갈아 끼우지 않고 흐림·덮개만 바꾸므로, 화면 전환이 부드럽게 이어집니다.
struct RunBackdrop: View {
    enum Style {
        /// 달리는 중: 그림을 또렷하게 보여 주고, 글자가 읽히도록 아래쪽만 살짝 어둡게.
        case clear
        /// 카운트다운·도착·결과: 흐리고 어둡게 눌러서 가운데 내용에 눈이 가게.
        case blurred
    }

    let imageName: String
    var style: Style

    var body: some View {
        JourneyBackground(imageName: imageName)
            .blur(radius: style == .blurred ? 9 : 0, opaque: true)
            // 흐림 효과는 자기 틀 안만 그리므로, 틀 자체를 화면 끝까지 넓혀 상태 막대 뒤가 비지 않게 합니다.
            .ignoresSafeArea()
            .overlay {
                ZStack {
                    LinearGradient(
                        stops: [
                            .init(color: .black.opacity(0), location: 0.39),
                            .init(color: .black.opacity(0.36), location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    Color.black.opacity(0.11)
                    Color(red: 25 / 255, green: 25 / 255, blue: 25 / 255)
                        .opacity(style == .blurred ? 0.49 : 0)
                }
                .ignoresSafeArea()
            }
            .accessibilityHidden(true)
    }
}

/// 러닝 화면 아래쪽의 알약 모양 버튼.
struct RunButtonStyle: ButtonStyle {
    enum Kind {
        /// 흰 버튼. 화면에서 가장 중요한 동작에 씁니다.
        case solid
        /// 배경이 비치는 유리 버튼.
        case glass
    }

    var kind: Kind = .solid
    @Environment(\.isEnabled) private var isEnabled

    static let height: CGFloat = 52

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(RunFont.bold(17, relativeTo: .headline))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(kind == .solid ? Color(white: 0.13) : .white)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .frame(height: Self.height)
            .modifier(RunButtonSurface(kind: kind, isPressed: configuration.isPressed))
            .contentShape(Capsule())
            .opacity(isEnabled ? 1 : 0.5)
    }
}

/// 버튼의 면. iOS 26부터는 누르면 스스로 반응하는 애플 유리를 쓰고, 그 전에는 비슷한 모양을 그립니다.
private struct RunButtonSurface: ViewModifier {
    let kind: RunButtonStyle.Kind
    let isPressed: Bool

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.glassEffect(.regular.tint(tint).interactive(), in: .capsule)
        } else {
            content
                .background { fallback }
                .scaleEffect(isPressed ? 0.97 : 1)
                .animation(.easeOut(duration: 0.15), value: isPressed)
        }
    }

    /// 유리만 쓰면 밝은 배경에서 흰 글자가 묻히고 흰 버튼에 배경색이 물들어서, 색을 섞어 또렷하게 합니다.
    private var tint: Color {
        switch kind {
        case .solid: .white.opacity(0.95)
        case .glass: .black.opacity(0.35)
        }
    }

    @ViewBuilder private var fallback: some View {
        switch kind {
        case .solid:
            Capsule().fill(.white.opacity(0.96))
        case .glass:
            Capsule()
                .fill(.ultraThinMaterial)
                .environment(\.colorScheme, .dark)
                .overlay { Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 1) }
        }
    }
}

/// 화면 아래 버튼 줄. 홈 막대가 있는 기기에서는 막대 바로 위에, 없는 기기에서는 가장자리에서 띄워 둡니다.
struct RunBottomBar<Content: View>: View {
    @Environment(\.runBottomPadding) private var bottomPadding
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 10) { content }
            .padding(.horizontal, 21)
            .padding(.bottom, bottomPadding)
    }
}

private struct RunBottomPaddingKey: EnvironmentKey {
    static let defaultValue: CGFloat = 2
}

extension EnvironmentValues {
    /// 아래 버튼 줄과 안전 영역 사이의 여백. `RunFlowView`가 기기에 맞춰 정해 줍니다.
    var runBottomPadding: CGFloat {
        get { self[RunBottomPaddingKey.self] }
        set { self[RunBottomPaddingKey.self] = newValue }
    }
}
