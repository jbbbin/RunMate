import SwiftUI
import WatchKit

/// 피그마 시안(Apple Watch 42mm, 187×223pt)에서 잰 값을 지금 화면 크기로 옮기는 기준입니다.
/// 40mm(162×197)에서는 약 0.87배, 49mm Ultra(205×251)에서는 약 1.1배가 됩니다.
@MainActor
enum WatchLayout {
    /// 시안 화면 크기(pt). 시계 영역까지 포함한 화면 전체입니다.
    static let designSize = CGSize(width: 187, height: 223)

    /// 지금 기기의 화면 전체 크기(pt).
    static var screenSize: CGSize {
        let size = WKInterfaceDevice.current().screenBounds.size
        return size.width > 0 && size.height > 0 ? size : designSize
    }

    /// 크기(글자, 버튼, 간격)에 곱하는 배율. 가로·세로 중 작은 쪽을 따라 화면 밖으로 넘치지 않게 합니다.
    static var scale: CGFloat {
        min(screenSize.width / designSize.width, screenSize.height / designSize.height)
    }

    /// 시안의 세로 위치(화면 맨 위 기준) → 지금 화면의 세로 위치.
    static func y(_ designValue: CGFloat) -> CGFloat {
        designValue * screenSize.height / designSize.height
    }

    /// 한글만 있는 글자에 곱하는 배율. 시안(피그마)은 한글을 같은 pt에서 워치 시스템 글꼴보다 약 1.2배 크게 그려서,
    /// 같은 pt를 쓰면 워치에서 한글이 작아 보입니다.
    static let hangulScale: CGFloat = 1.2
}

extension View {
    /// 시안의 글자 크기(pt)로 SF Compact를 씁니다.
    /// 화면 크기에 비례하고, 사용자가 글자를 키우면(Dynamic Type) 그만큼 더 커집니다. 기본보다 작게는 줄이지 않습니다.
    /// 한글만 있는 글자는 `hangul: true`로 시안과 같은 크기로 보이게 합니다(`WatchLayout.hangulScale`).
    func watchFont(
        _ designSize: CGFloat,
        weight: Font.Weight,
        italic: Bool = false,
        hangul: Bool = false,
        relativeTo textStyle: Font.TextStyle = .body
    ) -> some View {
        modifier(WatchFontModifier(
            designSize: hangul ? designSize * WatchLayout.hangulScale : designSize,
            weight: weight,
            italic: italic,
            textStyle: textStyle
        ))
    }

    /// 흐린 배경 위 흰 글자의 윤곽이 밝은 부분에 묻히지 않도록 아주 옅은 그림자를 깝니다.
    func legibleOnBackdrop() -> some View {
        shadow(color: .black.opacity(0.28), radius: 1.5, x: 0, y: 0.5)
    }
}

private struct WatchFontModifier: ViewModifier {
    let designSize: CGFloat
    let weight: Font.Weight
    let italic: Bool
    /// 사용자 글자 크기 배율(×100).
    @ScaledMetric private var dynamicTypePercent: CGFloat

    init(designSize: CGFloat, weight: Font.Weight, italic: Bool, textStyle: Font.TextStyle) {
        self.designSize = designSize
        self.weight = weight
        self.italic = italic
        _dynamicTypePercent = ScaledMetric(wrappedValue: 100, relativeTo: textStyle)
    }

    func body(content: Content) -> some View {
        // 작은 화면은 이미 `scale`로 줄였으므로, 글자 크기 설정은 키우는 방향으로만 반영합니다.
        let pointSize = designSize * WatchLayout.scale * max(dynamicTypePercent / 100, 1)
        let font = Font.system(size: pointSize, weight: weight)
        content.font(italic ? font.italic() : font)
    }
}

#Preview {
    let session = RunSession.preview(phase: .finished)
    VStack(spacing: 6) {
        Text("오늘의 기록").watchFont(14.72, weight: .bold, hangul: true, relativeTo: .headline)
        Text("\(RunFormat.kilometers(fromMeters: session.distanceMeters)) km")
            .watchFont(12.88, weight: .semibold, italic: true)
        Text("START").watchFont(27, weight: .heavy, italic: true)
    }
    .foregroundStyle(.white)
    .legibleOnBackdrop()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background { JourneyBackground(checkpoint: session.position.current, style: .blurred) }
    .environment(session)
}
