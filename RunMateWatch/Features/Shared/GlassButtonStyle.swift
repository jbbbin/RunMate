import SwiftUI

/// 배경 위에 올라가는 반투명 글래스 버튼. 크기는 라벨 쪽 `frame`으로 정합니다.
///
/// 시안의 watchOS 글래스(옅은 흰 막 + 빛을 받는 가장자리)를 고정된 레이어로 그립니다.
/// 뒤를 다시 흐리게 샘플링하지 않으므로(배경은 이미 흐림) 위에서 애니메이션이 돌아도 가볍습니다.
/// 눌리면 살짝 작아지고 밝아지며, 비활성이면 라벨이 흐려집니다.
struct GlassButtonStyle: ButtonStyle {
    enum Shape {
        case circle
        case capsule
    }

    var shape: Shape = .circle

    /// 글래스 위 글자·아이콘 색(시안 Labels/Primary #F2F4FC).
    static let labelColor = Color(red: 242 / 255, green: 244 / 255, blue: 252 / 255)

    func makeBody(configuration: Configuration) -> some View {
        GlassButtonBody(label: configuration.label, isPressed: configuration.isPressed, shape: shape)
    }
}

private struct GlassButtonBody: View {
    let label: ButtonStyleConfiguration.Label
    let isPressed: Bool
    let shape: GlassButtonStyle.Shape

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        label
            .foregroundStyle(GlassButtonStyle.labelColor)
            .opacity(isEnabled ? 1 : 0.55)
            .background {
                switch shape {
                case .circle: GlassSurface(outline: Circle(), style: .circle, isPressed: isPressed)
                case .capsule: GlassSurface(outline: Capsule(), style: .capsule, isPressed: isPressed)
                }
            }
            .contentShape(shape == .circle ? AnyShape(Circle()) : AnyShape(Capsule()))
            .scaleEffect(isPressed && !reduceMotion ? 0.95 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.75), value: isPressed)
    }
}

/// 글래스 면: 옅은 그늘 위 흰 막, 위아래로 옅게 도는 광택, 왼쪽 위·오른쪽 아래가 빛나는 테두리.
///
/// 흰 막만 얹으면 밝은 배경에서 버튼이 더 밝아져 흰 글자가 묻힙니다. 아래에 옅은 그늘을 먼저 깔면
/// 어두운 배경에서는 시안과 같은 만큼 밝아지고, 밝은 배경에서는 거의 밝아지지 않습니다(시안의 vibrant fill과 같은 성질).
private struct GlassSurface<Outline: InsettableShape>: View {
    let outline: Outline
    let style: GlassButtonStyle.Shape
    let isPressed: Bool

    var body: some View {
        outline
            .fill(.black.opacity(shadeOpacity))
            .overlay { outline.fill(.white.opacity(fillOpacity)) }
            .overlay {
                outline.fill(
                    LinearGradient(
                        colors: [.white.opacity(0.06), .white.opacity(0), .white.opacity(0.04)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
            .overlay {
                outline.strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(rimOpacity), location: 0),
                            .init(color: .white.opacity(rimOpacity * 0.2), location: 0.4),
                            .init(color: .white.opacity(rimOpacity * 0.2), location: 0.6),
                            .init(color: .white.opacity(rimOpacity * 0.75), location: 1),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.8
                )
            }
    }

    private var shadeOpacity: Double {
        switch style {
        case .circle: return 0.06
        case .capsule: return 0.12
        }
    }

    /// 시안: 원형(Button - Corner)은 흰색 10%, 캡슐(Button - Pill)은 더 밝게 비치는 채움(약 20%).
    private var fillOpacity: Double {
        switch style {
        case .circle: return isPressed ? 0.22 : 0.1
        case .capsule: return isPressed ? 0.32 : 0.2
        }
    }

    /// 원형은 또렷한 빛 테두리, 캡슐은 거의 보이지 않는 테두리(시안).
    private var rimOpacity: Double {
        switch style {
        case .circle: return 0.7
        case .capsule: return 0.2
        }
    }
}

#Preview {
    let session = RunSession.preview(phase: .paused)
    VStack(spacing: 12) {
        HStack(spacing: 20) {
            Button {} label: {
                Image(systemName: "pause.fill").font(.title3).frame(width: 54, height: 54)
            }
            Button {} label: {
                Image(systemName: "stop.fill").font(.title3).frame(width: 54, height: 54)
            }
            .disabled(true)
        }
        .buttonStyle(GlassButtonStyle())

        Button {} label: {
            Text("완료").watchFont(16, weight: .medium).frame(maxWidth: .infinity, minHeight: 41)
        }
        .buttonStyle(GlassButtonStyle(shape: .capsule))
        .padding(.horizontal, 18)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background { JourneyBackground(checkpoint: session.position.current, style: .blurred) }
    .environment(session)
}
