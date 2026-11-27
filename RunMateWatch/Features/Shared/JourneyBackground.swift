import SwiftUI

/// 체크포인트 배경 일러스트. 러닝 화면은 선명하게(`scene`), 나머지 화면은 흐리게(`blurred`) 깝니다.
///
/// 시계 영역까지 화면 전체를 덮고, 시안(42mm)에서 정한 구도를 화면 너비에 비례해 옮깁니다.
/// `blurred`는 미리 한 번 흐리게 그려 둔 이미지를 쓰므로 위에서 무엇이 움직여도 블러를 다시 계산하지 않고,
/// 밝은 배경(우유니, 남극 등)에서는 흰 글자가 읽히도록 스스로 더 어둡게 덮습니다.
struct JourneyBackground: View {
    enum Style {
        case scene
        case blurred
    }

    let checkpoint: JourneyCheckpoint
    var style: Style = .scene

    @State private var loadedBackdrop: JourneyBackdrop?

    var body: some View {
        GeometryReader { proxy in
            let framing = JourneyFraming(checkpoint)
            let frame = framing.frame(inScreenOf: proxy.size)
            ZStack(alignment: .topLeading) {
                Color.black
                illustration
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
                if style == .blurred, let backdrop {
                    JourneyBackdrop.dimColor.opacity(backdrop.dimming)
                }
                StatusBarShade()
                    .frame(height: 25 * proxy.size.height / WatchLayout.designSize.height)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
        .clipped()
        .ignoresSafeArea()
        .animation(.easeOut(duration: 0.2), value: backdrop?.assetName)
        .accessibilityHidden(true)
        .task(id: checkpoint.backgroundAssetName) {
            // 흐린 배경은 처음 한 번만 만듭니다. 선명한 러닝 화면에서도 미리 만들어 두면 기록 화면이 바로 뜹니다.
            let loaded = await JourneyBackdropCache.backdrop(
                named: checkpoint.backgroundAssetName,
                visibleRegion: JourneyFraming(checkpoint).visibleRegion
            )
            if style == .blurred { loadedBackdrop = loaded }
        }
    }

    @ViewBuilder
    private var illustration: some View {
        switch style {
        case .scene:
            Image(checkpoint.backgroundAssetName)
                .resizable()
                .scaledToFill()
        case .blurred:
            if let backdrop {
                Image(decorative: backdrop.image, scale: 1)
                    .resizable()
                    .transition(.opacity)
            }
        }
    }

    /// 지금 장소의 흐린 배경. 이미 만들어 둔 것이 있으면 첫 프레임부터 바로 씁니다.
    private var backdrop: JourneyBackdrop? {
        let name = checkpoint.backgroundAssetName
        if let loadedBackdrop, loadedBackdrop.assetName == name { return loadedBackdrop }
        return JourneyBackdropCache.cached(name)
    }
}

/// 시안(187×223pt 화면)에서 일러스트를 놓은 자리입니다. 화면 너비에 비례해 그대로 옮깁니다.
struct JourneyFraming {
    /// 일러스트 원본 비율(세로 / 가로). 에셋은 모두 430×917px입니다.
    static let aspectRatio: CGFloat = 917 / 430

    /// 시안 좌표(pt)로 본 그림의 왼쪽 위 모서리와 너비.
    let designOrigin: CGPoint
    let designWidth: CGFloat

    init(_ checkpoint: JourneyCheckpoint) {
        switch checkpoint.id {
        case "seoul":
            // 서울 시안: 남산타워 전망대가 시계 아래 오른쪽(y ≈ 50pt)에 오도록 그림을 올려 둡니다.
            designOrigin = CGPoint(x: -11, y: -45)
            designWidth = 198
        default:
            // 사하라 시안 기준. 다른 장소도 하늘과 랜드마크가 화면 위쪽에 오도록 같은 구도를 씁니다.
            designOrigin = CGPoint(x: 0, y: -65)
            designWidth = 192
        }
    }

    private var designHeight: CGFloat { designWidth * Self.aspectRatio }

    /// 화면 크기 `size`(시계 영역 포함)에서의 그림 자리.
    func frame(inScreenOf size: CGSize) -> CGRect {
        let scale = size.width / 187
        return CGRect(
            x: designOrigin.x * scale,
            y: designOrigin.y * scale,
            width: designWidth * scale,
            height: designHeight * scale
        )
    }

    /// 시안 화면에 보이는 그림 영역(그림 기준 0…1, 위가 0).
    var visibleRegion: CGRect {
        CGRect(
            x: -designOrigin.x / designWidth,
            y: -designOrigin.y / designHeight,
            width: 187 / designWidth,
            height: 223 / designHeight
        )
        .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
    }
}

/// 시계 글자가 밝은 하늘에 묻히지 않도록 화면 맨 위를 아주 살짝 어둡게 합니다(시안 Rectangle 72).
private struct StatusBarShade: View {
    var body: some View {
        LinearGradient(
            stops: [
                .init(color: .black.opacity(0.11), location: 0.045),
                .init(color: .black.opacity(0), location: 0.59),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

#Preview("서울 · 흐림") {
    let session = RunSession.preview(phase: .idle, baseJourneyMeters: 3_000)
    JourneyBackground(checkpoint: session.position.current, style: .blurred)
        .environment(session)
}

#Preview("서울 · 선명") {
    let session = RunSession.preview(phase: .running, baseJourneyMeters: 3_000)
    JourneyBackground(checkpoint: session.position.current)
        .environment(session)
}

#Preview("남극 · 흐림") {
    let session = RunSession.preview(phase: .idle, baseJourneyMeters: 9_300_000)
    JourneyBackground(checkpoint: session.position.current, style: .blurred)
        .environment(session)
}
