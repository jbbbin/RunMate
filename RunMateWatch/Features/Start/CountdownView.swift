import SwiftUI

/// 3 → 2 → 1을 1초 간격으로 크게 보여 준 뒤 `onFinished()`를 한 번 부릅니다.
/// 숫자마다 살짝 커졌다 자리 잡는 등장과 손목 탭(햅틱)이 있고, 끝나기 전에 화면이 사라지면 시작하지 않습니다.
struct CountdownView: View {
    @Environment(RunSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let onFinished: () -> Void

    /// 몇 번째 박자인지(1 → "3", 2 → "2", 3 → "1"). 0이면 아직 숫자가 없습니다.
    @State private var beat = 0
    @State private var hasFinished = false

    private static let beats = 3
    /// 카운트다운 전체 길이(초). 숫자 하나에 1초씩입니다.
    static let duration = TimeInterval(beats)

    var body: some View {
        ZStack {
            if beat > 0 {
                // 시안은 Inter 120pt. SF Compact는 숫자 높이가 낮아 128pt로 같은 크기를 맞추고, 눈으로 본 중심을 살짝 올립니다.
                Text("\(Self.beats + 1 - beat)")
                    .font(.system(size: 128 * WatchLayout.scale, weight: .bold).italic())
                    .foregroundStyle(.white)
                    .legibleOnBackdrop()
                    .offset(y: -2.5 * WatchLayout.scale)
                    .id(beat)
                    .transition(digitTransition)
            }
        }
        // 시안처럼 시계 영역까지 포함한 화면 정중앙에 둡니다.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .background { JourneyBackground(checkpoint: session.position.current, style: .blurred) }
        .sensoryFeedback(.selection, trigger: beat) { _, new in new > 0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(beat > 0 ? "\(Self.beats + 1 - beat)" : "곧 러닝을 시작해요")
        .accessibilityAddTraits(.updatesFrequently)
        .task { await countDown() }
    }

    /// 새 숫자는 크게 나타나며 자리 잡고, 이전 숫자는 작아지며 사라집니다. 동작 줄이기 설정이면 페이드만.
    private var digitTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .scale(scale: 1.35).combined(with: .opacity),
            removal: .scale(scale: 0.8).combined(with: .opacity)
        )
    }

    /// 시작 시각을 기준으로 박자를 맞춰 1초씩 밀리지 않게 합니다.
    /// 화면이 사라져 작업이 취소되면 `sleep`이 던지므로 `onFinished`에 닿지 않습니다.
    private func countDown() async {
        let clock = ContinuousClock()
        let start = clock.now
        for next in 1...Self.beats {
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.35, dampingFraction: 0.7)) {
                beat = next
            }
            do {
                try await clock.sleep(until: start + .seconds(next), tolerance: .milliseconds(20))
            } catch {
                return
            }
        }
        guard !hasFinished else { return }
        hasFinished = true
        onFinished()
    }
}

#Preview {
    CountdownView(onFinished: {})
        .environment(RunSession.preview(phase: .idle, baseJourneyMeters: 3_000))
}

#Preview("사하라") {
    CountdownView(onFinished: {})
        .environment(RunSession.preview(phase: .idle, baseJourneyMeters: 1_483_000))
}
