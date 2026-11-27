import SwiftUI

/// 첫 화면: 흐린 배경 한가운데 큰 글래스 START 버튼 하나.
///
/// 탭하면 `RootView`가 권한 요청·센서 준비를 기다리는 동안 이 화면을 `.disabled`로 막습니다.
/// 그동안 버튼 테두리를 따라 도는 호로 "준비 중"을 보여 줘서, 다시 누르지 않아도 되고 멈춘 것처럼 보이지 않게 합니다.
struct StartView: View {
    @Environment(RunSession.self) private var session
    @Environment(\.isEnabled) private var isEnabled
    let onStart: () -> Void

    /// 준비가 금방 끝나면 깜빡이지 않도록 잠깐 기다렸다가 준비 표시를 띄웁니다.
    @State private var showsPreparing = false

    var body: some View {
        let diameter = 107 * WatchLayout.scale
        Button(action: onStart) {
            Text("START")
                .watchFont(27, weight: .bold, italic: true, relativeTo: .title3)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, diameter * 0.1)
                .frame(width: diameter, height: diameter)
        }
        .buttonStyle(GlassButtonStyle(shape: .circle))
        .overlay {
            if showsPreparing {
                PreparingArc()
                    .frame(width: diameter, height: diameter)
                    .transition(.opacity)
            }
        }
        .accessibilityLabel("러닝 시작")
        .accessibilityValue(isEnabled ? "" : "준비 중")
        .accessibilityHint(isEnabled ? "3초 카운트다운 후 러닝을 기록해요" : "")
        // 시안처럼 시계 영역까지 포함한 화면 정중앙에 둡니다.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .background { JourneyBackground(checkpoint: session.position.current, style: .blurred) }
        .task(id: isEnabled) {
            guard !isEnabled else {
                showsPreparing = false
                return
            }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.2)) { showsPreparing = true }
        }
    }
}

/// 버튼 테두리를 따라 도는 짧은 호(준비 중 표시).
///
/// 준비 중에는 건강 권한 시트가 이 화면을 흐리게 덮은 채로 오래 떠 있을 수 있습니다.
/// 그 아래에서 60fps로 계속 돌면 시스템이 화면 전체 블러를 매 프레임 다시 계산하므로,
/// 1초에 12칸씩만 끊어 돌리고, 앱이 가려졌거나(비활성) 손목을 내린 동안에는 멈춥니다.
private struct PreparingArc: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    /// 한 바퀴를 나누는 칸 수이자 초당 칸 수(= 1초에 한 바퀴).
    private static let steps: Double = 12

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / Self.steps, paused: scenePhase != .active || isLuminanceReduced)) { context in
            // 실기기 워치(arm64_32)의 32비트 `Int`를 넘지 않도록 `Double`로 계산합니다.
            let step = (context.date.timeIntervalSinceReferenceDate * Self.steps)
                .rounded(.down)
                .truncatingRemainder(dividingBy: Self.steps)
            Circle()
                .trim(from: 0, to: 0.22)
                .stroke(GlassButtonStyle.labelColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .padding(1.25)
                .rotationEffect(.degrees(step / Self.steps * 360))
        }
        .accessibilityHidden(true)
    }
}

#Preview("시작") {
    StartView(onStart: {})
        .environment(RunSession.preview(phase: .idle, baseJourneyMeters: 3_000))
}

#Preview("준비 중") {
    StartView(onStart: {})
        .disabled(true)
        .environment(RunSession.preview(phase: .idle, baseJourneyMeters: 3_000))
}

#Preview("우유니") {
    StartView(onStart: {})
        .environment(RunSession.preview(phase: .idle, baseJourneyMeters: 6_683_000))
}
