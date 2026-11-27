import SwiftUI

/// 러닝 첫 페이지: 지금 지나는 곳의 일러스트 앞에서 캐릭터가 달리고, 위에는 다음 체크포인트까지의 진행 막대와
/// 실시간 심박, 아래에는 이번 러닝 거리가 보입니다.
struct RunningMetricsPage: View {
    @Environment(RunSession.self) private var session
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @Environment(\.scenePhase) private var scenePhase

    /// 이 페이지가 지금 실제로 보이는지. 다른 페이지나 도착 축하에 가려져 있으면 움직임을 멈춥니다.
    var isVisible: Bool = true
    var characterColor: RunningCharacterView.CapColor = .yellow

    var body: some View {
        RunningLayoutReader { layout in
            VStack(spacing: 0) {
                progressBar(layout)
                    .padding(.top, layout.y(41))

                HeartRateBadge(heartRate: session.heartRate, beats: isLive, layout: layout)
                    .legibilityShadow(layout)
                    .legibilityScrim(layout)
                    .padding(.top, layout(8.7))

                RunningCharacterView(color: characterColor, isRunning: isLive)
                    .frame(width: layout(76), height: layout(89.5))
                    .offset(y: layout(2.5))
                    .frame(maxHeight: .infinity)

                distance(layout)
                    .padding(.bottom, layout.y(20))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(alignment: .bottom) { bottomScrim(layout) }
            .background { CrossfadingJourneyBackground(checkpoint: session.position.current, style: .scene) }
        }
    }

    /// 캐릭터와 하트를 움직여도 되는 때: 달리는 중이고, 이 페이지가 켜진 화면에 보일 때만.
    private var isLive: Bool {
        session.phase == .running && isVisible && !isLuminanceReduced && scenePhase == .active
    }

    // MARK: 진행 막대

    private func progressBar(_ layout: RunningLayout) -> some View {
        let position = session.position
        return JourneyProgressBar(progress: position.segmentProgress)
            .frame(height: layout(6))
            // 밝은 하늘 위에서도 반투명 트랙의 윤곽이 남도록.
            .shadow(color: .black.opacity(0.3), radius: layout(2.5))
            .padding(.horizontal, layout(16))
            // 체크포인트를 넘으면 새 구간의 막대로 바꿉니다(100% → 0%로 거꾸로 줄어드는 모습을 보이지 않게).
            .id(position.current.id)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(position.next.map { "\($0.name)까지" } ?? "여정 완주")
            .accessibilityValue(position.next == nil ? "" : "\(Int(position.segmentProgress * 100))퍼센트")
    }

    // MARK: 거리

    private func distance(_ layout: RunningLayout) -> some View {
        let kilometers = RunFormat.kilometers(fromMeters: session.distanceMeters)
        return HStack(alignment: .firstTextBaseline, spacing: layout(3)) {
            Text(kilometers)
                .font(.system(size: layout(24), weight: .black))
                .monospacedDigit()
            Text("km")
                .font(.system(size: layout(16), weight: .semibold))
        }
        .foregroundStyle(.white)
        // "123.45 km"처럼 길어져도 한 줄에 들어가도록.
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .padding(.horizontal, layout(12))
        .legibilityShadow(layout)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("거리")
        .accessibilityValue(RunSpeech.distance(meters: session.distanceMeters))
    }

    /// 디자인의 아래쪽 어둠(높이 98pt, 아래로 갈수록 검정 74%). 밝은 사진에서도 거리 숫자가 읽힙니다.
    private func bottomScrim(_ layout: RunningLayout) -> some View {
        LinearGradient(
            stops: [
                .init(color: .black.opacity(0), location: 0.21),
                .init(color: .black.opacity(0.74), location: 0.96),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: layout.y(98))
        .allowsHitTesting(false)
    }
}

/// 체크포인트가 바뀌면 배경을 뚝 바꾸지 않고 겹쳐서 넘깁니다.
struct CrossfadingJourneyBackground: View {
    let checkpoint: JourneyCheckpoint
    var style: JourneyBackground.Style = .scene

    var body: some View {
        ZStack {
            JourneyBackground(checkpoint: checkpoint, style: style)
                .id(checkpoint.id)
                .transition(.opacity)
        }
        .animation(.easeInOut(duration: 0.8), value: checkpoint.id)
    }
}

#Preview("서울 · 달리는 중") {
    RunningMetricsPage()
        .environment(RunSession.preview(phase: .running))
}

#Preview("사하라 · 일시정지") {
    RunningMetricsPage()
        .environment(RunSession.preview(phase: .paused, baseJourneyMeters: 1_483_000))
}

#Preview("우유니(밝은 배경) · 긴 거리") {
    RunningMetricsPage()
        .environment(RunSession.preview(phase: .running, baseJourneyMeters: 6_683_000, distanceMeters: 123_450))
}

#Preview("여정 완주(남극)") {
    RunningMetricsPage()
        .environment(RunSession.preview(phase: .running, baseJourneyMeters: 9_283_000))
}
