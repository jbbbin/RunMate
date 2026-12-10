import SwiftUI

@main
struct RunMateApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var session = AppSession()
    @State private var rooms: RoomStore
    @State private var runs: RunCoordinator
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false

    init() {
        // 러닝 코디네이터는 워치가 먼저 시작한 러닝을 받아야 해서 앱이 켜질 때 바로 만듭니다.
        let rooms = RoomStore()
        _rooms = State(initialValue: rooms)
        _runs = State(initialValue: RunCoordinator.live(rooms: rooms))
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                if hasCompletedOnboarding || runs.activeRun != nil {
                    ContentView()
                } else {
                    OnboardingView { hasCompletedOnboarding = true }
                }
            }
            .environment(session)
            .environment(rooms)
            .environment(runs)
            .task { await session.restoreSession() }
        }
    }
}
