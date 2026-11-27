import SwiftUI

/// 러닝 둘째 페이지: 경과 시간과 일시정지/재개, 러닝 종료 버튼.
///
/// 버튼 모양은 화면의 자체 상태가 아니라 `session.phase`만 따릅니다.
/// 탭해도 측정기가 실제로 멈췄다고(재개됐다고) 알려올 때까지는 바뀌지 않습니다.
struct RunningControlsPage: View {
    @Environment(RunSession.self) private var session

    /// 이 페이지가 지금 보이는지. 다른 페이지로 넘어가면 종료 확인 상태를 풉니다.
    var isVisible: Bool = true

    /// "러닝 종료"를 한 번 눌러 확인을 기다리는 중인지. (`requiresEndConfirmation` 참고)
    @State private var isEndArmed = false

    /// 러닝 종료를 두 번 탭으로 받을지.
    ///
    /// 시계가 이 페이지에만 있어서 달리는 내내 이 페이지를 켜 두기 쉽고, 종료 버튼은 일시정지 바로 옆입니다.
    /// 실수로 스친 한 번에 러닝이 끝나 기록이 둘로 쪼개지지 않도록, 첫 탭은 "한 번 더 탭"으로 바뀌기만 하고
    /// 3초 안의 두 번째 탭에서 끝냅니다. 디자인대로 한 번에 끝내려면 false로 바꾸세요.
    static let requiresEndConfirmation = true
    /// 확인을 기다리는 시간. 지나면 원래 버튼으로 돌아갑니다.
    static let endConfirmationWindow: Duration = .seconds(3)

    var body: some View {
        RunningLayoutReader { layout in
            VStack(spacing: layout(11)) {
                RunClockText(layout: layout)

                HStack(alignment: .top, spacing: layout(20)) {
                    pauseResumeControl(layout)
                    endControl(layout)
                }
            }
            .padding(.top, layout.y(53))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background { CrossfadingJourneyBackground(checkpoint: session.position.current, style: .blurred) }
        }
        .task(id: isEndArmed) {
            // 확인 없이 시간이 지나면 조용히 원래대로.
            guard isEndArmed else { return }
            try? await Task.sleep(for: Self.endConfirmationWindow)
            if !Task.isCancelled { isEndArmed = false }
        }
        .onChange(of: isVisible) { isEndArmed = false }
        .onChange(of: session.phase) { isEndArmed = false }
        .sensoryFeedback(trigger: isEndArmed) { _, isArmed in isArmed ? .warning : nil }
    }

    // MARK: 일시정지 / 재개

    private func pauseResumeControl(_ layout: RunningLayout) -> some View {
        let isPaused = session.phase == .paused
        return control(
            title: isPaused ? "러닝 재개" : "일시정지",
            layout: layout,
            action: { isPaused ? session.resume() : session.pause() },
            icon: { Image(systemName: isPaused ? "play.fill" : "pause.fill") }
        )
        .disabled(session.isEnding)
    }

    // MARK: 러닝 종료

    private func endControl(_ layout: RunningLayout) -> some View {
        control(
            title: session.isEnding ? "저장 중" : (isEndArmed ? "한 번 더 탭" : "러닝 종료"),
            // 캡션이 바뀌어도 VoiceOver에는 늘 같은 이름으로 읽힙니다.
            accessibilityLabel: session.isEnding ? "러닝 저장 중" : "러닝 종료",
            accessibilityHint: endHint,
            layout: layout,
            action: endTapped,
            icon: {
                if session.isEnding {
                    ProgressView()
                } else {
                    Image(systemName: "stop.fill")
                        .foregroundStyle(isEndArmed ? Self.confirmTint : GlassButtonStyle.labelColor)
                }
            }
        )
        .overlay(alignment: .top) {
            // 확인 대기 중임을 알리는 테두리. 버튼 원 위에만 얹습니다.
            if isEndArmed, !session.isEnding {
                Circle()
                    .strokeBorder(Self.confirmTint, lineWidth: layout(2))
                    .frame(width: layout(54.4), height: layout(54.4))
                    .allowsHitTesting(false)
            }
        }
        // 저장하는 동안에는 다시 누를 수 없습니다(모델도 `isEnding` 중의 `end()`는 무시합니다).
        .disabled(session.isEnding)
        .animation(.easeOut(duration: 0.15), value: isEndArmed)
    }

    private var endHint: String {
        guard Self.requiresEndConfirmation, !session.isEnding else { return "" }
        return isEndArmed ? "한 번 더 탭하면 러닝을 끝내고 저장합니다" : "두 번 탭해야 러닝이 끝납니다"
    }

    private func endTapped() {
        guard !session.isEnding else { return }
        if Self.requiresEndConfirmation, !isEndArmed {
            isEndArmed = true
            return
        }
        isEndArmed = false
        Task { await session.end() }
    }

    // MARK: 공통 버튼

    /// 동그란 글래스 버튼 + 아래 캡션. 캡션은 버튼의 접근성 이름으로만 읽힙니다.
    private func control<Icon: View>(
        title: String,
        accessibilityLabel: String? = nil,
        accessibilityHint: String = "",
        layout: RunningLayout,
        action: @escaping () -> Void,
        @ViewBuilder icon: () -> Icon
    ) -> some View {
        VStack(spacing: layout(11)) {
            Button(action: action) {
                icon()
                    .font(.system(size: layout(19.2), weight: .bold))
                    .frame(width: layout(54.4), height: layout(54.4))
            }
            .buttonStyle(GlassButtonStyle())
            .accessibilityLabel(accessibilityLabel ?? title)
            .accessibilityHint(accessibilityHint)

            Text(title)
                .font(.system(size: layout(11.2), weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .fixedSize()
                .legibilityShadow(layout)
                .accessibilityHidden(true)
        }
        // 캡션이 버튼보다 넓어도 두 버튼 사이 간격은 디자인 그대로 둡니다.
        .frame(width: layout(54.4))
    }

    /// 종료 확인 대기 색.
    private static let confirmTint = Color(red: 1, green: 0.42, blue: 0.38)
}

/// 러닝 경과 시간 "42:34". 값은 항상 `session.elapsedTime(at:)`에서 오므로 일시정지 구간이 빠지고,
/// 멈춰 있는 동안에는 숫자도 그대로 서 있습니다.
private struct RunClockText: View {
    @Environment(RunSession.self) private var session
    let layout: RunningLayout

    /// 초가 바뀌는 순간에 맞춘 시간표의 기준 시각. 달리기 시작(재개)할 때마다 다시 맞춥니다.
    @State private var tickAnchor = Date()

    var body: some View {
        Group {
            if session.phase == .running {
                // 1초에 한 번만 갱신합니다. Always On(초당 1회 제한)에서도 그대로 유효합니다.
                TimelineView(.periodic(from: tickAnchor, by: 1)) { context in
                    clock(session.elapsedTime(at: context.date))
                }
            } else {
                clock(session.elapsedTime(at: .now))
            }
        }
        .onChange(of: session.phase, initial: true) { alignTicks() }
    }

    private func clock(_ elapsed: TimeInterval) -> some View {
        Text(RunFormat.runningClock(elapsed))
            .font(.system(size: layout(40), weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(.white)
            // "1:02:34"가 되어도 40mm 화면 한 줄에 들어가도록.
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, layout(10))
            .frame(height: layout(48))
            .legibilityShadow(layout)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("경과 시간")
            .accessibilityValue(RunSpeech.duration(seconds: elapsed.isFinite ? Int(max(elapsed, 0)) : 0))
            .accessibilityAddTraits(.updatesFrequently)
    }

    /// 갱신 시각을 경과 시간의 초 경계 바로 뒤(0.05초)로 맞춥니다.
    /// 아무 때나 1초마다 깨우면 경계 근처에서 같은 초가 두 번 보이거나 한 초를 건너뛸 수 있습니다.
    private func alignTicks() {
        let now = Date()
        let elapsed = session.elapsedTime(at: now)
        let intoSecond = elapsed - elapsed.rounded(.down)
        tickAnchor = now.addingTimeInterval(0.05 - intoSecond)
    }
}

#Preview("달리는 중") {
    RunningControlsPage()
        .environment(RunSession.preview(phase: .running))
}

#Preview("일시정지") {
    RunningControlsPage()
        .environment(RunSession.preview(phase: .paused))
}

#Preview("1시간 이상") {
    RunningControlsPage()
        .environment(RunSession.preview(phase: .paused, distanceMeters: 10_430))
}
