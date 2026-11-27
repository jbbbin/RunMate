import SwiftUI

@main
struct RunMateWatchApp: App {
    @State private var session = RunMateWatchApp.makeSession()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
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
