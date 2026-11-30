import SwiftUI

struct ContentView: View {
    @Environment(AppSession.self) private var session
    @Environment(RunCoordinator.self) private var runs
    @State private var selectedTab = MainTab.running

    private enum MainTab: Hashable {
        case running
        case rooms
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView()
                .tabItem { Label("러닝", systemImage: "figure.run") }
                .tag(MainTab.running)
            RoomsView()
                .tabItem { Label("방", systemImage: "house.lodge") }
                .tag(MainTab.rooms)
        }
        .tint(.accentColor)
        .preferredColorScheme(.light)
        // 러닝은 iPhone에서도, 워치에서도 시작될 수 있어 어느 탭에 있든 여기서 전체 화면으로 띄웁니다.
        .fullScreenCover(item: Binding(
            get: { runs.activeRun },
            set: { if $0 == nil { runs.close() } }
        )) { run in
            RunFlowView(session: run) { runs.close() }
        }
        .alert("확인이 필요해요", isPresented: Binding(
            get: { session.errorMessage != nil },
            set: { if !$0 { session.errorMessage = nil } }
        )) {
            Button("확인", role: .cancel) { session.errorMessage = nil }
        } message: {
            Text(session.errorMessage ?? "")
        }
    }
}

#Preview {
    let rooms = RoomStore(defaults: UserDefaults(suiteName: "RunMate.CanvasPreview")!)
    return ContentView()
        .environment(AppSession())
        .environment(rooms)
        .environment(RunCoordinator.preview(rooms: rooms))
}
