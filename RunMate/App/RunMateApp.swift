import SwiftUI

@main
struct RunMateApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var session: AppSession
    @State private var rooms: RoomStore
    @State private var records: RunRecordStore
    @State private var runs: RunCoordinator
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false

    init() {
        // 러닝 코디네이터는 워치가 먼저 시작한 러닝을 받아야 해서 앱이 켜질 때 바로 만듭니다.
        let rooms = RoomStore()
        let records = RunRecordStore()
        let session = AppSession(records: records)
        rooms.updateSelf(nickname: session.profile?.nickname, entries: records.entries)
        _rooms = State(initialValue: rooms)
        _records = State(initialValue: records)
        _session = State(initialValue: session)
        _runs = State(initialValue: RunCoordinator.live(
            rooms: rooms,
            records: RunRecorder(session: session, rooms: rooms, records: records)
        ))
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                if runs.activeRun != nil || (hasCompletedOnboarding && session.profile != nil) {
                    ContentView()
                } else if hasCompletedOnboarding {
                    NicknameSetupView()
                } else {
                    OnboardingView { hasCompletedOnboarding = true }
                }
            }
            .environment(session)
            .environment(rooms)
            .environment(records)
            .environment(runs)
            .onChange(of: records.entries) { updateSelf() }
            .onChange(of: session.profile?.nickname) { updateSelf() }
            // 앱을 열 때마다 아직 올리지 못한 프로필과 기록을 다시 올려 봅니다.
            .onChange(of: scenePhase, initial: true) { _, phase in
                guard phase == .active else { return }
                Task { await session.sync() }
            }
        }
    }

    private func updateSelf() {
        rooms.updateSelf(nickname: session.profile?.nickname, entries: records.entries)
    }
}
