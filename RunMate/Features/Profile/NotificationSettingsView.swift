import SwiftUI
import UIKit
import UserNotifications

struct NotificationSettingsView: View {
    @AppStorage(ProfileNotifications.milestoneKey) private var milestone = true
    @Environment(\.openURL) private var openURL
    @State private var showsPermissionAlert = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("알림")
                    .font(ProfileStyle.sectionTitle)
                    .accessibilityAddTraits(.isHeader)

                row("마일스톤 달성 알림", "마일스톤을 달성했을 때 알림이 가요", isOn: $milestone)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .profileScreen("알림 설정")
        .task {
            if milestone {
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
    static let milestoneKey = "notifications.milestone"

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

    /// 첫 러닝을 시작할 때 알림을 허용할지 묻습니다. 이미 골랐거나 마일스톤 알림을 꺼 두었으면 묻지 않습니다.
    static func requestMilestonePermission() async {
        guard isMilestoneOn else { return }
        _ = await requestPermission()
    }

    private static var isMilestoneOn: Bool { UserDefaults.standard.object(forKey: milestoneKey) as? Bool ?? true }

    @MainActor
    static func postMilestone(_ checkpoint: String, runID: UUID) async {
        guard isMilestoneOn,
              UIApplication.shared.applicationState != .active else { return }

        let center = UNUserNotificationCenter.current()
        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional || status == .ephemeral,
              isMilestoneOn,
              UIApplication.shared.applicationState != .active else { return }

        let content = UNMutableNotificationContent()
        content.title = "마일스톤을 달성했어요"
        content.body = "\(checkpoint)에 도착했어요!"
        content.sound = .default
        let request = UNNotificationRequest(identifier: "run.milestone.\(runID).\(checkpoint)", content: content, trigger: nil)
        try? await center.add(request)
    }
}
