import SwiftUI

@main
struct RunMateApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var session: AppSession
    @State private var rooms: RoomStore
    @State private var records: RunRecordStore
    @State private var runs: RunCoordinator
    /// 핀한 방의 거리를 워치에 알립니다. 앱이 켜져 있는 동안 계속 들고 있어야 합니다.
    private let watchJourney: WatchJourneySync
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false

    init() {
        // 러닝 코디네이터는 워치가 먼저 시작한 러닝을 받아야 해서 앱이 켜질 때 바로 만듭니다.
        var roomService: RoomServicing = FirestoreRoomService()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-RunMateDemoServer") {
            roomService = DemoRoomService(server: .sample(), userID: "demo-me")
        }
        #endif
        let rooms = RoomStore(service: roomService)
        let records = RunRecordStore()
        let session = AppSession(records: records, roomService: roomService)
        rooms.updateSelf(nickname: session.profile?.nickname, entries: records.entries)
        _rooms = State(initialValue: rooms)
        _records = State(initialValue: records)
        _session = State(initialValue: session)
        let runs = RunCoordinator.live(
            rooms: rooms,
            records: RunRecorder(session: session, rooms: rooms, records: records)
        )
        _runs = State(initialValue: runs)
        let channel = PhoneWatchJourneyChannel(onRun: { runs.receiveFinishedRun($0) })
        watchJourney = WatchJourneySync(rooms: rooms, records: records, channel: channel)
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
            .onChange(of: session.profile?.nickname) {
                updateSelf()
                startRoomSync()
            }
            .onChange(of: rooms.hasSharingConsent) { Task { await session.sync() } }
            // 앱을 열 때마다 아직 올리지 못한 프로필과 기록을 다시 올려 봅니다.
            .onChange(of: scenePhase, initial: true) { _, phase in
                switch phase {
                case .active:
                    Task { await session.sync() }
                    startRoomSync()
                // 화면을 보지 않는 동안에는 친구 소식을 받지 않아 배터리와 서버 사용량을 아낍니다. 내 상태는 계속 보냅니다.
                case .background: rooms.stopSync()
                default: break
                }
            }
        }
    }

    /// 닉네임을 정하기 전에는 게스트 계정을 만들지 않습니다.
    private func startRoomSync() {
        guard session.profile != nil, !session.isDeletingAccount else { return }
        Task { await rooms.startSync() }
    }

    private func updateSelf() {
        rooms.updateSelf(nickname: session.profile?.nickname, entries: records.entries)
    }
}
