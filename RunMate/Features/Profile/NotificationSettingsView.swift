import SwiftUI
import UIKit
import UserNotifications

struct NotificationSettingsView: View {
    @AppStorage(ProfileNotifications.roomJoinKey) private var roomJoin = true
    @AppStorage(ProfileNotifications.runningActivityKey) private var runningActivity = false
    @AppStorage(ProfileNotifications.milestoneKey) private var milestone = true
    @Environment(\.openURL) private var openURL
    @State private var showsPermissionAlert = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("알림")
                    .font(ProfileStyle.sectionTitle)
                    .accessibilityAddTraits(.isHeader)

                row("방 참여 알림", "방에 새로운 사람이 참여했을 때 알림이 가요", isOn: $roomJoin)
                row("러닝 활동 알림", "같은 방의 친구가 러닝을 시작하거나 완료했을 때 알림이 가요", isOn: $runningActivity)
                row("마일스톤 달성 알림", "마일스톤을 달성했을 때 알림이 가요", isOn: $milestone)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .profileScreen("알림 설정")
        .task {
            if roomJoin || runningActivity || milestone {
                _ = await ProfileNotifications.requestPermission()
            }
        }
        .alert("알림 권한", isPresented: $showsPermissionAlert) {
            Button("설정 열기") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            }
            Button("닫기", role: .cancel) {}
        } message: {
            Text("알림을 받으려면 iPhone 설정에서 RunMate 알림을 허용해 주세요.")
        }
    }

    private func row(_ title: String, _ subtitle: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(JourneyFont.bodyBold)
                Text(subtitle).font(JourneyFont.caption).foregroundStyle(ProfileStyle.secondary)
            }
            .padding(.trailing, 8)
        }
        .tint(.green)
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(minHeight: 72)
        .profileCard()
        .onChange(of: isOn.wrappedValue) { _, enabled in
            guard enabled else { return }
            Task {
                if !(await ProfileNotifications.requestPermission()) { showsPermissionAlert = true }
            }
        }
    }
}

enum ProfileNotifications {
    static let roomJoinKey = "notifications.roomJoin"
    static let runningActivityKey = "notifications.runningActivity"
    static let milestoneKey = "notifications.milestone"
    static let keys = [roomJoinKey, runningActivityKey, milestoneKey]

    static func requestPermission() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        case .denied:
            return false
        default:
            return true
        }
    }

    @MainActor
    static func postMilestone(_ checkpoint: String, runID: UUID) async {
        guard UserDefaults.standard.object(forKey: milestoneKey) as? Bool ?? true,
              UIApplication.shared.applicationState != .active else { return }

        let center = UNUserNotificationCenter.current()
        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional || status == .ephemeral,
              UserDefaults.standard.object(forKey: milestoneKey) as? Bool ?? true,
              UIApplication.shared.applicationState != .active else { return }

        let content = UNMutableNotificationContent()
        content.title = "마일스톤을 달성했어요"
        content.body = "\(checkpoint)에 도착했어요!"
        content.sound = .default
        let request = UNNotificationRequest(identifier: "run.milestone.\(runID).\(checkpoint)", content: content, trigger: nil)
        try? await center.add(request)
    }
}
