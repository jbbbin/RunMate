import SwiftUI

/// 러닝 한 번의 화면 흐름: 준비 → 카운트다운 → 러닝 → 결과. 체크포인트에 닿으면 러닝 위에 축하 화면이 뜹니다.
///
/// `ContentView`가 진행 중인 러닝(`RunCoordinator.activeRun`)이 있을 때 전체 화면으로 띄웁니다.
struct RunFlowView: View {
    let session: RunSession
    /// 결과 화면을 닫거나 시작에 실패해 돌아갈 때.
    let onClose: () -> Void

    @Environment(\.openURL) private var openURL

    /// 지금 보여 줄 장면. `RunSession.Phase`에서 화면 전환에 필요한 구분만 뽑은 것입니다.
    private enum Scene: Equatable {
        case preparing, countdown, running, checkpoint, result
    }

    private var scene: Scene {
        switch session.phase {
        case .preparing: return .preparing
        case .countdown: return .countdown
        case .running, .paused: return session.arrivedCheckpointName == nil ? .running : .checkpoint
        case .finished: return .result
        }
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                switch session.phase {
                case .preparing:
                    ProgressView()
                        .controlSize(.large)
                        .tint(.white)
                        .accessibilityLabel("러닝 준비 중")
                case .countdown(let endsAt):
                    RunningCountdownView(endsAt: endsAt)
                        .transition(.opacity)
                case .running, .paused:
                    RunningView(session: session)
                        // 축하 화면 뒤에서는 흐린 배경만 보이도록 숨깁니다.
                        .opacity(scene == .checkpoint ? 0 : 1)
                        .accessibilityHidden(scene == .checkpoint)
                        .transition(.opacity)
                case .finished(let result):
                    RunningResultView(result: result, onClose: onClose)
                        .transition(.opacity)
                }

                if let name = session.arrivedCheckpointName, session.isActive {
                    CheckpointView(placeName: name) { session.acknowledgeArrival() }
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .alert("달리던 러닝을 불러왔어요", isPresented: .constant(session.asksToResume)) {
                Button("이어서 달리기") { session.resume() }
                Button("여기까지 저장") { session.finishInterruptedRun() }
            } message: {
                Text("러닝 중에 앱이 꺼졌어요. \(RunFormat.kilometers(session.distanceMeters))km까지 저장되어 있고, 앱이 꺼져 있던 동안의 거리와 시간은 빠져 있어요.")
            }
            // 홈 막대가 있으면 버튼을 막대 바로 위에, 없으면 화면 가장자리에서 띄워 놓습니다.
            .environment(\.runBottomPadding, geometry.safeAreaInsets.bottom > 0 ? 2 : 16)
        }
        .background {
            RunBackdrop(imageName: session.place.imageName, style: scene == .running ? .clear : .blurred)
        }
        .animation(.easeInOut(duration: 0.35), value: scene)
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled()
        .alert("거리를 잴 수 없어요", isPresented: Binding(
            get: { session.failure == .cannotMeasure },
            set: { if !$0 { closeFailure() } }
        )) {
            Button("설정 열기") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                closeFailure()
            }
            Button("닫기", role: .cancel) { closeFailure() }
        } message: {
            Text("달린 거리를 재려면 위치 권한이 필요해요. 설정에서 위치 접근을 허용해 주세요.")
        }
    }

    /// 되살린 러닝은 저장된 거리가 있으므로, 권한이 없어도 화면을 닫지 않고 멈춘 상태로 둡니다.
    private func closeFailure() {
        if session.interruptedAt == nil { onClose() } else { session.dismissFailure() }
    }
}

#Preview("러닝") {
    RunFlowView(session: .preview(.running), onClose: {})
}

#Preview("체크포인트") {
    RunFlowView(session: .preview(.running, arrived: true), onClose: {})
}

#Preview("결과") {
    RunFlowView(session: .preview(.finished(.preview)), onClose: {})
}
