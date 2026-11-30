import SwiftUI

/// 달리는 중의 화면: 구간 진행 막대, 지금 있는 곳, 시계, 달린 거리, 달리는 캐릭터, 일시정지·종료 버튼.
struct RunningView: View {
    let session: RunSession
    @State private var confirmsEnd = false

    private var isPaused: Bool { session.phase == .paused }

    var body: some View {
        VStack(spacing: 0) {
            header
            GeometryReader { geometry in
                runner(in: geometry.size)
            }
            RunBottomBar {
                Button(isPaused ? "다시 달리기" : "일시정지") {
                    if isPaused { session.resume() } else { session.pause() }
                }
                .buttonStyle(RunButtonStyle(kind: .glass))
                .accessibilityIdentifier("run.pause")

                Button("러닝 종료") { confirmsEnd = true }
                    .buttonStyle(RunButtonStyle(kind: .solid))
                    .accessibilityIdentifier("run.end")
            }
            .disabled(session.isEnding)
        }
        // 실수로 눌러 기록이 끝나 버리지 않도록 한 번 더 묻습니다.
        .alert("러닝을 종료할까요?", isPresented: $confirmsEnd) {
            Button("종료", role: .destructive) {
                Task { await session.end() }
            }
            Button("계속 달리기", role: .cancel) {}
        }
        .sensoryFeedback(.impact, trigger: isPaused)
    }

    private var header: some View {
        VStack(spacing: 0) {
            RunProgressBar(value: session.journeyProgress)
                .padding(.horizontal, 37)
                .padding(.top, 30)
                .accessibilityLabel("다음 체크포인트까지의 진행률")
                .accessibilityValue("\(Int(session.journeyProgress * 100))퍼센트")

            Text(session.journey.placeName)
                .font(RunFont.bold(27.8, relativeTo: .title))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.top, 19)
                .padding(.horizontal, 24)

            RunStopwatch(session: session)
                .padding(.top, 4)
        }
        .foregroundStyle(.white)
    }

    /// 달린 거리와 캐릭터. 시안에서는 머리글과 버튼 사이 공간의 위쪽 61% 지점부터 놓입니다.
    private func runner(in size: CGSize) -> some View {
        let distanceHeight: CGFloat = 76
        let gap: CGFloat = 27
        // 작은 기기에서는 캐릭터를 줄여 버튼과 겹치지 않게 합니다.
        let characterHeight = min(197, max(size.height - distanceHeight - gap - 24, 90))
        let free = max(size.height - distanceHeight - gap - characterHeight, 0)
        return VStack(spacing: gap) {
            distance
                .frame(height: distanceHeight)
            CharacterAnimationView(animation: .run(.yellow), isPlaying: !isPaused)
                .frame(height: characterHeight)
                .background(alignment: .bottom) { groundShadow }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, free * 0.61)
    }

    private var distance: some View {
        HStack(alignment: .lastTextBaseline, spacing: 4.7) {
            Text(RunFormat.kilometers(session.distanceMeters))
                .font(RunFont.bold(64, relativeTo: .largeTitle))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.default, value: RunFormat.kilometers(session.distanceMeters))
            Text("km")
                .font(RunFont.regular(31.25, relativeTo: .title))
        }
        .foregroundStyle(.white)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .padding(.horizontal, 24)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("달린 거리")
        .accessibilityValue("\(RunFormat.kilometers(session.distanceMeters))킬로미터")
    }

    /// 캐릭터 발밑의 옅은 그림자.
    private var groundShadow: some View {
        Ellipse()
            .fill(.black.opacity(0.34))
            .frame(width: 163, height: 35)
            .blur(radius: 20)
            .offset(y: 24)
    }
}

/// 러닝 시계. 1/100초까지 보여 주므로 이 글자만 따로 자주 다시 그립니다.
private struct RunStopwatch: View {
    let session: RunSession
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        // 멈춰 있을 때는 시간표를 세워서 다시 그리지 않습니다.
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: session.phase != .running || scenePhase != .active)) { context in
            let elapsed = session.elapsed(at: context.date)
            Text(RunFormat.stopwatch(elapsed))
                .font(RunFont.regular(20, relativeTo: .title3))
                .monospacedDigit()
                .accessibilityLabel("러닝 시간")
                .accessibilityValue(RunFormat.spokenDuration(elapsed))
        }
    }
}

/// 구간 진행 막대.
struct RunProgressBar: View {
    /// 0…1
    let value: Double

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.35))
                Capsule().fill(.white)
                    .frame(width: max(geometry.size.width * min(max(value, 0), 1), value > 0 ? 6 : 0))
            }
        }
        .frame(height: 6)
        .animation(.easeOut(duration: 0.4), value: value)
    }
}

#Preview("달리는 중") {
    RunningView(session: .preview(.running))
        .background { RunBackdrop(imageName: "SeoulRunning", style: .clear) }
}

#Preview("일시정지") {
    RunningView(session: .preview(.paused, distanceMeters: 12_910, elapsed: 58 * 60 + 29.42))
        .background { RunBackdrop(imageName: "Suwon", style: .clear) }
}
