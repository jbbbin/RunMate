import SwiftUI
import UIKit

struct ContentView: View {
    @Environment(AppSession.self) private var session
    @Environment(RunCoordinator.self) private var runs
    @State private var selectedTab = MainTab.running
    @State private var profilePath: [ProfileRoute] = []
    @State private var showsKeyboard = false

    var body: some View {
        GeometryReader { geometry in
            TabView(selection: $selectedTab) {
                HomeView(profilePath: $profilePath)
                    .toolbar(.hidden, for: .tabBar)
                    .tabItem { Label(MainTab.running.title, systemImage: MainTab.running.symbol) }
                    .tag(MainTab.running)
                RoomsView()
                    .toolbar(.hidden, for: .tabBar)
                    .tabItem { Label(MainTab.rooms.title, systemImage: MainTab.rooms.symbol) }
                    .tag(MainTab.rooms)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !showsKeyboard, selectedTab == .rooms || profilePath.count <= 1 {
                    MainTabBar(selection: $selectedTab)
                        .padding(.bottom, 20 - min(geometry.safeAreaInsets.bottom, 34))
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            showsKeyboard = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            showsKeyboard = false
        }
        .tint(.black)
        .preferredColorScheme(.light)
        // 러닝은 iPhone에서도, 워치에서도 시작될 수 있어 어느 탭에 있든 여기서 전체 화면으로 띄웁니다.
        .fullScreenCover(item: Binding(
            get: { runs.activeRun },
            set: { if $0 == nil { runs.close() } }
        )) { run in
            RunFlowView(session: run) { runs.close() }
                .tint(.accentColor)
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
