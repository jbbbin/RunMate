import SwiftUI

/// 워치 앱의 화면 흐름: START → 카운트다운 → 러닝 → 오늘의 기록.
/// 러닝 중/종료 여부는 `RunSession.phase`가 유일한 기준이고, 카운트다운만 화면 쪽 상태입니다.
struct RootView: View {
    @Environment(RunSession.self) private var session
    /// iPhone 앱이 보낸 "러닝 시작" 요청함.
    @State private var startRequests = PhoneStartRequests.shared
    @State private var isCountingDown = RootView.startsInCountdown
    @State private var isPreparing = false
    /// 화면이 바뀔 때마다 1씩 늘려, 새 화면이 이전 화면 위에서 나타나게 합니다.
    @State private var screenOrder = 0

    var body: some View {
        ZStack {
            Group {
                switch screen {
                case .start:
                    StartView(onStart: beginCountdown)
                        .disabled(isPreparing)
                case .countdown:
                    CountdownView(onFinished: startRun)
                case .running:
                    RunningView(initialPage: RootView.initialRunningPage)
                case .summary(let summary):
                    SummaryView(summary: summary, onDone: session.reset)
                }
            }
            .transition(.screenCrossfade)
            .zIndex(Double(screenOrder))

            // 체크포인트 도착 축하는 러닝 중이든 기록 화면이든 그 위에 뜹니다.
            if let arrival = session.pendingArrival {
                CheckpointArrivalView(checkpoint: arrival, onDismiss: session.acknowledgeArrival)
                    .transition(.opacity)
                    .zIndex(Double(screenOrder) + 1)
            }
        }
        .animation(.easeInOut(duration: screenTransitionDuration), value: screen.id)
        .animation(.easeInOut(duration: 0.3), value: session.pendingArrival)
        .onChange(of: screen.id) { screenOrder += 1 }
        // iPhone에서 시작 버튼을 누르면 워치 앱이 깨어나 여기로 옵니다. 앱이 막 켜진 경우도 받도록 처음에도 확인합니다.
        .onChange(of: startRequests.count, initial: true) { handlePhoneStartRequest() }
        .alert(
            failureTitle,
            isPresented: Binding(
                get: { session.failure != nil },
                set: { if !$0 { session.dismissFailure() } }
            ),
            presenting: session.failure
        ) { _ in
            Button("확인", role: .cancel) {}
        } message: { failure in
            Text(failure.message)
        }
    }

    /// 실패 알림 제목. 본문은 `WorkoutError.message`를 그대로 씁니다.
    private var failureTitle: String {
        switch session.failure {
        case .saveFailed:
            return "러닝은 끝났어요"
        case .sessionFailed where session.phase != .idle:
            return "측정이 중단됐어요"
        default:
            return "러닝을 시작할 수 없어요"
        }
    }

    // MARK: - Debug 진입점 (`DebugScreen` 참고)

    private static var startsInCountdown: Bool {
        #if DEBUG
        return DebugScreen.current == .countdown
        #else
        return false
        #endif
    }

    private static var initialRunningPage: RunningView.Page {
        #if DEBUG
        if let screen = DebugScreen.current, screen == .controls || screen == .paused { return .controls }
        #endif
        return .metrics
    }

    private enum Screen {
        case start, countdown, running
        case summary(RunSummary)

        var id: String {
            switch self {
            case .start: return "start"
            case .countdown: return "countdown"
            case .running: return "running"
            case .summary: return "summary"
            }
        }
    }

    private var screen: Screen {
        switch session.phase {
        case .finished(let summary): return .summary(summary)
        case .running, .paused: return .running
        case .idle: return isCountingDown ? .countdown : .start
        }
    }

    /// START 탭: 권한 요청과 센서 준비가 끝나야 카운트다운으로 넘어갑니다.
    private func beginCountdown() {
        guard !isPreparing else { return }
        isPreparing = true
        Task {
            let ready = await session.prepare()
            isPreparing = false
            isCountingDown = ready
            // iPhone 앱도 같은 숫자를 세도록 알립니다.
            if ready { session.announceCountdown(seconds: CountdownView.duration) }
        }
    }

    /// iPhone에서 온 시작 요청을 START를 누른 것처럼 처리합니다. 이미 달리는 중이면 아무 일도 하지 않습니다.
    private func handlePhoneStartRequest() {
        guard startRequests.takePending() else { return }
        switch screen {
        case .start:
            beginCountdown()
        case .summary:
            // 지난 기록 화면이 떠 있었다면 닫고 새로 시작합니다.
            session.reset()
            beginCountdown()
        case .countdown, .running:
            break
        }
    }

    private func startRun() {
        Task {
            await session.start()
            isCountingDown = false
        }
    }
}

/// 화면 전환(새 화면이 나타나는) 시간.
private let screenTransitionDuration = 0.35

private extension AnyTransition {
    /// 새 화면이 위에서 서서히 나타나는 동안 이전 화면은 그대로 남아 있다가 끝나면 사라집니다.
    /// 둘 다 불투명한 배경을 깔고 있어서, 함께 흐려지면 중간에 화면 전체가 어두워지는 깜빡임이 생깁니다.
    static var screenCrossfade: AnyTransition {
        .asymmetric(
            insertion: .opacity,
            removal: .opacity.animation(.linear(duration: 0.01).delay(screenTransitionDuration))
        )
    }
}

#Preview {
    RootView()
        .environment(RunSession.preview())
}

#Preview("권한 거부") {
    RootView()
        .environment(RunSession.preview(failure: .authorizationDenied))
}

#Preview("기록 저장 실패") {
    RootView()
        .environment(RunSession.preview(phase: .finished, failure: .saveFailed("")))
}
