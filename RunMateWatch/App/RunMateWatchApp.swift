import HealthKit
import SwiftUI
import WatchKit

@main
struct RunMateWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchAppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var session = RunMateWatchApp.makeSession()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { session.reconnectToPhone() }
                }
        }
    }

    @MainActor
    private static func makeSession() -> RunSession {
        #if DEBUG
        if let screen = DebugScreen.current { return screen.makeSession() }
        #endif
        return .live()
    }
}

/// iPhone 앱이 "러닝 시작"을 부탁하면 시스템이 워치 앱을 깨워 여기로 알려 줍니다.
/// (iPhone 쪽: `HKHealthStore.startWatchApp(toHandle:)`)
final class WatchAppDelegate: NSObject, WKApplicationDelegate {
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        Task { @MainActor in PhoneStartRequests.shared.add() }
    }
}

/// iPhone에서 온 시작 요청을 화면(`RootView`)이 가져갈 때까지 맡아 둡니다.
///
/// 앱이 막 켜지는 중이라 화면이 아직 없을 때 요청이 먼저 올 수 있어서, 바로 처리하지 않고 여기에 쌓아 둡니다.
@MainActor
@Observable
final class PhoneStartRequests {
    static let shared = PhoneStartRequests()

    /// 요청이 올 때마다 1씩 늘어납니다. 화면은 이 값이 바뀌는 것을 보고 `takePending()`을 부릅니다.
    private(set) var count = 0
    @ObservationIgnored private var hasPending = false

    func add() {
        hasPending = true
        count += 1
    }

    /// 아직 처리하지 않은 요청이 있으면 `true`를 돌려주고 비웁니다.
    func takePending() -> Bool {
        defer { hasPending = false }
        return hasPending
    }
}
