import SwiftUI

struct HomeView: View {
    @Environment(RoomStore.self) private var rooms
    @Environment(RunCoordinator.self) private var runs
    @State private var showsSettings = false

    var body: some View {
        NavigationStack {
            Group {
                if let room = rooms.pinnedRoom {
                    RunningDashboard(room: room) { runs.start(journey: RunJourney(room: room)) }
                        .background { JourneyBackground(imageName: room.location.runningImage) }
                        .navigationTitle(room.location.name)
                } else {
                    ContentUnavailableView("핀한 방이 없어요", systemImage: "house.lodge", description: Text("방 탭에서 함께 달릴 여정을 선택해 주세요."))
                        .navigationTitle("러닝")
                }
            }
            .navigationBarTitleDisplayMode(.large)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("설정", systemImage: "gearshape") { showsSettings = true }
                        .tint(.white)
                        .accessibilityIdentifier("running.settings")
                }
            }
        }
        .sheet(isPresented: $showsSettings) { ProfileView() }
    }
}
