import SwiftUI

struct ContentView: View {
    @Environment(RunCoordinator.self) private var runs
    @Environment(RoomStore.self) private var rooms
    @State private var hasAskedConsent = false
    @State private var selectedTab = MainTab.running
    @State private var profilePath: [ProfileRoute] = []
    @State private var lightScreens: Set<UUID> = []

    var body: some View {
        // 손가락을 따라 움직이는 선택 표시까지 iOS가 그리도록 기본 탭바를 그대로 씁니다.
        TabView(selection: $selectedTab) {
            HomeView(profilePath: $profilePath)
                .tabItem { Label(MainTab.running.title, systemImage: MainTab.running.symbol) }
                .tag(MainTab.running)
            RoomsView()
                .tabItem { Label(MainTab.rooms.title, systemImage: MainTab.rooms.symbol) }
                .tag(MainTab.rooms)
        }
        .environment(\.lightScreens, $lightScreens)
        .tint(lightScreens.isEmpty ? .white : .black)
        .preferredColorScheme(lightScreens.isEmpty ? .dark : .light)
        // 동의 화면이 생기기 전에 들어간 방이 있거나, 앱을 다시 설치해 방만 돌아왔을 때 한 번 묻습니다.
        .sheet(isPresented: Binding(
            get: { needsConsent && !hasAskedConsent },
            set: { if !$0 { hasAskedConsent = true } }
        )) { SharingConsentSheet() }
        // 러닝은 iPhone에서도, 워치에서도 시작될 수 있어 어느 탭에 있든 여기서 전체 화면으로 띄웁니다.
        .fullScreenCover(item: Binding(
            get: { runs.activeRun },
            set: { if $0 == nil { runs.close() } }
        )) { run in
            RunFlowView(session: run) { runs.close() }
                .tint(.accentColor)
        }
    }

    private var needsConsent: Bool {
        !rooms.hasSharingConsent && runs.activeRun == nil && rooms.rooms.contains { $0.kind == .group }
    }
}

#Preview {
    let rooms = RoomStore(defaults: UserDefaults(suiteName: "RunMate.CanvasPreview")!)
    let records = RunRecordStore(url: .temporaryDirectory.appending(path: "CanvasPreviewRecords.json"))
    return ContentView()
        .environment(AppSession(records: records))
        .environment(rooms)
        .environment(records)
        .environment(RunCoordinator.preview(rooms: rooms))
}
