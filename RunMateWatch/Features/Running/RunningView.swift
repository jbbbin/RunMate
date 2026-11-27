import SwiftUI

/// 러닝 중 화면. 좌우로 넘기는 두 페이지입니다: 달리는 캐릭터와 거리·심박(`metrics`), 시계와 버튼(`controls`).
/// 페이지 점은 시스템 표시(아래 가운데)를 그대로 씁니다.
struct RunningView: View {
    enum Page: Hashable {
        case metrics
        case controls
    }

    @Environment(RunSession.self) private var session
    @State private var page: Page
    /// 재개가 확인될 때마다 올라가는 번호. 달리는 화면으로 돌아가는 작업을 다시 시작시킵니다.
    @State private var resumeCount = 0

    /// 재개한 뒤 달리는 화면으로 돌아가기까지의 틈. 버튼이 "일시정지"로 바뀐 것을 확인할 시간입니다.
    static let returnToMetricsDelay: Duration = .milliseconds(700)

    init(initialPage: Page = .metrics) {
        _page = State(initialValue: initialPage)
    }

    var body: some View {
        TabView(selection: $page) {
            // 도착 축하가 덮고 있는 동안에는 뒤에서 캐릭터를 돌리지 않습니다.
            RunningMetricsPage(isVisible: page == .metrics && session.pendingArrival == nil)
                .tag(Page.metrics)

            RunningControlsPage(isVisible: page == .controls)
                .tag(Page.controls)
        }
        .tabViewStyle(.page)
        .onChange(of: session.phase) { old, new in
            // 화면이 아니라 모델이 재개를 확인했을 때만(버튼·시스템 재개 모두).
            if old == .paused, new == .running { resumeCount += 1 }
        }
        .task(id: resumeCount) {
            // 다시 달리기 시작했으면 손대지 않아도 캐릭터 화면으로 돌아갑니다.
            guard resumeCount > 0, page == .controls else { return }
            try? await Task.sleep(for: Self.returnToMetricsDelay)
            guard !Task.isCancelled, session.phase == .running else { return }
            withAnimation { page = .metrics }
        }
    }
}

#Preview("달리는 중") {
    RunningView()
        .environment(RunSession.preview(phase: .running))
}

#Preview("버튼 페이지") {
    RunningView(initialPage: .controls)
        .environment(RunSession.preview(phase: .running))
}

#Preview("일시정지") {
    RunningView(initialPage: .controls)
        .environment(RunSession.preview(phase: .paused, baseJourneyMeters: 1_483_000))
}
