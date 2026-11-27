import SwiftUI

/// 다음 체크포인트까지의 진행 막대. 반투명 트랙 위에 흰색으로 채웁니다. 높이는 바깥에서 `frame(height:)`로 정합니다.
struct JourneyProgressBar: View {
    /// 구간 진행률 0…1. 범위를 벗어나거나 NaN이면 보정합니다.
    var progress: Double

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { proxy in
            let width = fillWidth(in: proxy.size)
            Capsule()
                .fill(.white)
                .frame(width: width)
                // 채움이 실제로 한 픽셀 이상 늘 때만 부드럽게 이어 붙입니다.
                .animation(.easeOut(duration: 0.6), value: width)
        }
        .background(.white.opacity(0.4), in: Capsule())
    }

    /// 채움 너비(pt). 화면 픽셀 단위로 맞춥니다.
    ///
    /// 거리 값은 몇 초마다 들어오지만 한 구간이 수십~수백 km라 한 번에 늘어나는 양은 1픽셀에 한참 못 미칩니다.
    /// 그 변화마다 애니메이션을 돌리면 보이는 것 없이 화면만 60fps로 계속 다시 그리게 되므로, 픽셀이 바뀔 때만 움직입니다.
    private func fillWidth(in size: CGSize) -> CGFloat {
        let scale = max(displayScale, 1)
        let pixels = (size.width * fraction * scale).rounded()
        // 0%여도 출발점이 보이도록 최소한 동그란 점 하나는 남깁니다.
        return max(size.height, pixels / scale)
    }

    private var fraction: Double {
        progress.isFinite ? min(max(progress, 0), 1) : 0
    }
}

#Preview("진행률") {
    VStack(spacing: 16) {
        JourneyProgressBar(progress: 0).frame(height: 6)
        JourneyProgressBar(progress: 0.22).frame(height: 6)
        JourneyProgressBar(progress: 1).frame(height: 6)
    }
    .padding(16)
    .background(.blue)
}
