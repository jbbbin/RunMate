import SwiftUI

struct HomeView: View {
    @Environment(RoomStore.self) private var rooms
    @Environment(RunCoordinator.self) private var runs
    @Binding var profilePath: [ProfileRoute]

    var body: some View {
        NavigationStack(path: $profilePath) {
            Group {
                if let room = rooms.pinnedRoom {
                    RunningDashboard(
                        room: room,
                        onSettings: { profilePath = [.settings] },
                        onStart: { runs.start(journey: RunJourney(room: room)) }
                    )
                    .background { JourneyBackground(imageName: room.location.imageName) }
                    .toolbar(.hidden, for: .navigationBar)
                } else {
                    ContentUnavailableView("핀한 방이 없어요", systemImage: "house.lodge", description: Text("방 탭에서 함께 달릴 여정을 선택해 주세요."))
                        .navigationTitle("러닝")
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("설정", systemImage: "gearshape") { profilePath = [.settings] }
                                    .tint(.black)
                                    .accessibilityIdentifier("running.settings")
                            }
                        }
                        .lightScreen()
                }
            }
            .navigationDestination(for: ProfileRoute.self) { route in
                switch route {
                case .settings: ProfileView()
                case .edit: ProfileEditView().toolbar(.hidden, for: .tabBar)
                case .notifications: NotificationSettingsView().toolbar(.hidden, for: .tabBar)
                case .sharingConsent: SharingConsentSettingsView().toolbar(.hidden, for: .tabBar)
                case .deleteAccount: DeleteAccountView().toolbar(.hidden, for: .tabBar)
                case .privacyPolicy: PrivacyPolicyView().toolbar(.hidden, for: .tabBar)
                case .termsOfService: TermsOfServiceView().toolbar(.hidden, for: .tabBar)
                }
            }
        }
    }
}
