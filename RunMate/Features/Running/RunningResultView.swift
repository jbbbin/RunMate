import SwiftUI

/// 러닝이 끝난 뒤의 결과 화면: 한마디, 캐릭터, 이동거리·시간·페이스.
struct RunningResultView: View {
    let result: RunResult
    let onClose: () -> Void

    @State private var showsConfetti = false

    /// 말풍선 문구. 이번 러닝에서 체크포인트를 지났으면 그 소식을, 아니면 격려를 전합니다.
    private var message: String {
        if let name = result.passedCheckpointName {
            return "\(name)\(name.objectParticle) 돌파했네요!"
        }
        return "오늘도 수고했어요!"
    }

    var body: some View {
        // 시안의 위치 그대로, 화면 한가운데를 기준으로 놓습니다.
        ZStack {
            Image("RunConfetti")
                .resizable()
                .frame(width: 394, height: 394)
                .scaleEffect(showsConfetti ? 1 : 0.6)
                .opacity(showsConfetti ? 1 : 0)
                .offset(y: -4)
                .accessibilityHidden(true)

            Image("RunResultCharacters")
                .resizable()
                .scaledToFit()
                .frame(width: 314, height: 200)
                .offset(y: -47)
                .accessibilityHidden(true)

            Text(message)
                .font(RunFont.bold(18.2, relativeTo: .headline))
                .tracking(-0.73)
                .foregroundStyle(Color(white: 0.13))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 44)
                .frame(height: 46)
                .background { SpeechBubble().fill(.white.opacity(0.92)) }
                .padding(.horizontal, 24)
                .offset(y: -201)

            stats
                .offset(y: 157)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .overlay(alignment: .topTrailing) {
            Button(action: onClose) {
                Image("RunCloseIcon")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 5)
            .padding(.trailing, 20)
            .accessibilityLabel("닫기")
            .accessibilityIdentifier("run.result.close")
        }
        .sensoryFeedback(.success, trigger: showsConfetti)
        .onAppear {
            withAnimation(.spring(duration: 0.6, bounce: 0.3)) { showsConfetti = true }
        }
    }

    private var stats: some View {
        VStack(spacing: 9.3) {
            statRow("이동거리", value: "\(RunFormat.kilometers(result.distanceMeters))km")
            statRow("시간", value: RunFormat.duration(result.duration))
                .accessibilityValue(RunFormat.spokenDuration(result.duration))
            statRow("페이스", value: RunFormat.pace(result.paceSecondsPerKilometer))
        }
        .frame(width: 247)
    }

    private func statRow(_ title: String, value: String) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Text(title)
                .font(RunFont.regular(24.8, relativeTo: .title2))
                .foregroundStyle(.white.opacity(0.8))
            Spacer(minLength: 0)
            Text(value)
                .font(RunFont.bold(28, relativeTo: .title))
                .monospacedDigit()
                .foregroundStyle(.white)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }
}

/// 꼬리가 아래 오른쪽으로 난 말풍선.
private struct SpeechBubble: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path(roundedRect: rect, cornerRadius: rect.height / 2, style: .continuous)
        // 시안에서 꼬리는 말풍선 폭의 75% 지점 아래에 있습니다.
        let tipX = rect.minX + rect.width * 0.75
        let tail = CGSize(width: 16, height: 9)
        path.move(to: CGPoint(x: tipX - tail.width / 2, y: rect.maxY - 1))
        path.addLine(to: CGPoint(x: tipX + tail.width / 2, y: rect.maxY - 1))
        path.addQuadCurve(
            to: CGPoint(x: tipX - tail.width / 2, y: rect.maxY - 1),
            control: CGPoint(x: tipX + 1, y: rect.maxY + tail.height * 2 - 1)
        )
        path.closeSubpath()
        return path
    }
}

#Preview("체크포인트 통과") {
    RunningResultView(result: .preview, onClose: {})
        .background { RunBackdrop(imageName: "SeoulRunning", style: .blurred) }
}
