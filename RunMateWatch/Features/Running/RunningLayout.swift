import SwiftUI

/// 러닝 화면들의 치수 기준. 디자인(Apple Watch 42mm, 187×223pt)의 숫자를 그대로 적고
/// 실제 화면 크기에 맞춰 늘리거나 줄입니다. 40mm(162×197)부터 Ultra 49mm(205×251)까지 같은 비율로 보입니다.
struct RunningLayout: Equatable {
    /// 디자인 프레임 크기(pt).
    static let designSize = CGSize(width: 187, height: 223)

    /// 안전 영역을 무시한 화면 전체 크기(pt).
    let size: CGSize

    /// 글자·아이콘·간격에 쓰는 배율. 가로·세로 중 더 빠듯한 쪽을 따라가서 넘치지 않습니다.
    var scale: CGFloat {
        guard size.width > 0, size.height > 0 else { return 1 }
        return min(size.width / Self.designSize.width, size.height / Self.designSize.height)
    }

    /// 디자인 치수(pt) → 현재 화면 치수(pt). 예: `layout(24)`
    func callAsFunction(_ designPoints: CGFloat) -> CGFloat {
        designPoints * scale
    }

    /// 화면 위에서부터의 디자인 y좌표 → 현재 화면 y좌표. 화면 비율이 조금 달라도 위아래 여백이 같이 늘어납니다.
    func y(_ designY: CGFloat) -> CGFloat {
        guard size.height > 0 else { return designY }
        return designY * size.height / Self.designSize.height
    }
}

/// 화면 전체 크기를 재서 `RunningLayout`을 넘겨주는 컨테이너. 내용은 안전 영역 밖(시계 줄 아래)까지 깔립니다.
struct RunningLayoutReader<Content: View>: View {
    @ViewBuilder var content: (RunningLayout) -> Content

    var body: some View {
        GeometryReader { proxy in
            content(RunningLayout(size: proxy.size))
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// 사진 위 흰 글자가 밝은 배경(우유니·남극 등)에서도 읽히도록 얹는 옅은 그림자.
    func legibilityShadow(_ layout: RunningLayout) -> some View {
        shadow(color: .black.opacity(0.45), radius: layout(2), x: 0, y: layout(0.5))
    }

    /// 작은 글자 뒤에 까는, 가장자리가 없는 옅은 어둠.
    /// 어두운 배경에서는 보이지 않고, 눈·하늘처럼 밝은 배경에서만 글자를 받쳐 줍니다.
    func legibilityScrim(_ layout: RunningLayout) -> some View {
        background {
            EllipticalGradient(stops: [
                .init(color: .black.opacity(0.36), location: 0),
                .init(color: .black.opacity(0.28), location: 0.5),
                .init(color: .black.opacity(0), location: 1),
            ])
            .padding(.horizontal, -layout(16))
            .padding(.vertical, -layout(8))
            .allowsHitTesting(false)
        }
    }
}

#Preview("배율 확인") {
    RunningLayoutReader { layout in
        VStack {
            Text("scale \(layout.scale, specifier: "%.3f")")
            Text("\(Int(layout.size.width))×\(Int(layout.size.height))")
        }
        .font(.system(size: layout(14)))
    }
}
