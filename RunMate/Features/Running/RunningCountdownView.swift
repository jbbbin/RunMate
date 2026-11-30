import SwiftUI

/// 러닝 시작 전 3·2·1을 세는 화면. 배경은 `RunFlowView`가 흐리게 깔아 줍니다.
struct RunningCountdownView: View {
    /// 카운트다운이 끝나는 시각. 이때 러닝이 시작됩니다.
    let endsAt: Date

    var body: some View {
        // 숫자는 1초에 한 번만 바뀌지만, 바뀌는 순간을 놓치지 않도록 조금 더 자주 확인합니다.
        TimelineView(.periodic(from: .now, by: 0.1)) { context in
            let number = Self.number(remaining: endsAt.timeIntervalSince(context.date))
            Text("\(number)")
                .font(.system(size: 120, weight: .semibold).italic())
                .monospacedDigit()
                .foregroundStyle(.white)
                .contentTransition(.numericText(countsDown: true))
                .animation(.snappy(duration: 0.3), value: number)
                .accessibilityLabel("\(number)초 뒤 시작")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // 시안처럼 상태 막대까지 포함한 화면 한가운데에 둡니다.
        .ignoresSafeArea()
        .sensoryFeedback(.impact(weight: .medium), trigger: endsAt)
    }

    /// 남은 시간(초)을 화면에 보여 줄 숫자로 바꿉니다. 3에서 시작해 1에서 멈춥니다.
    static func number(remaining: TimeInterval) -> Int {
        min(max(Int(remaining.rounded(.up)), 1), Int(RunSession.countdownSeconds))
    }
}

#Preview {
    RunningCountdownView(endsAt: .now.addingTimeInterval(3))
        .background { RunBackdrop(imageName: "SeoulRunning", style: .blurred) }
}
