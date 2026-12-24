import Foundation
import WatchConnectivity

/// 워치 ↔ iPhone 동기화의 경계입니다. 앱에서는 `PhoneRunSync`, 프리뷰와 데모에서는 `LocalOnlyRunSync`를 씁니다.
@MainActor
protocol RunSyncing: AnyObject {
    /// iPhone이 핀한 방의 거리를 알려 올 때마다 불립니다. 워치 앱을 켤 때 마지막으로 받은 값도 한 번 들어옵니다.
    var onJourney: (@MainActor (WatchJourney) -> Void)? { get set }
    /// 받을 준비를 합니다. `onJourney`를 정한 뒤에 부르고, 여러 번 불러도 괜찮습니다.
    func activate()
    /// 아직 iPhone에 더해지지 않은 러닝을 보냅니다. iPhone이 멀리 있으면 시스템이 갖고 있다가 연결되면 전합니다.
    /// 같은 내용이면 시스템이 다시 보내지 않으므로 여러 번 불러도 괜찮습니다.
    func send(_ runs: [RunSummary])
}

/// WatchConnectivity로 iPhone 앱과 주고받는 실제 구현입니다.
@MainActor
final class PhoneRunSync: NSObject, RunSyncing {
    var onJourney: (@MainActor (WatchJourney) -> Void)?
    /// 연결할 준비가 끝나면 보낼 러닝.
    private var runs: [RunSummary] = []
    /// iPhone 앱을 새로 설치한 뒤에도 다시 전해지도록 앱을 켤 때마다 바뀌는 값을 넣습니다.
    private let launchID = UUID().uuidString
    /// 한 번에 보낼 개수. 보낼 수 있는 크기에 한계가 있어, iPhone이 기록했다고 알려 오면 나머지를 이어서 보냅니다.
    /// iPhone이 알려 주는 개수(`RunRecordStore.recordedWatchRunIDs`)보다 작아야 합니다.
    private static let batchSize = 30

    func activate() {
        guard WCSession.isSupported(), WCSession.default.activationState != .activated else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func send(_ runs: [RunSummary]) {
        self.runs = runs
        flush()
    }

    private func flush() {
        guard !runs.isEmpty, WCSession.isSupported(), WCSession.default.activationState == .activated,
              let context = WatchPayload.encode(Array(runs.prefix(Self.batchSize))) else { return }
        // 보내지 못해도 러닝은 워치에 남아 있고, 앱을 다시 열 때 또 보냅니다.
        try? WCSession.default.updateApplicationContext(context.merging(["launch": launchID]) { value, _ in value })
    }

    /// 콜백은 임의 큐에서 오므로 값만 꺼내 메인 액터로 넘깁니다.
    nonisolated private func deliver(_ context: [String: Any]) {
        guard let journey = WatchPayload.decode(WatchJourney.self, from: context) else { return }
        Task { @MainActor in self.onJourney?(journey) }
    }
}

extension PhoneRunSync: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?
    ) {
        deliver(session.receivedApplicationContext)
        Task { @MainActor in self.flush() }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        deliver(applicationContext)
    }
}

/// 동기화 없이 워치 로컬 데이터만 쓰는 구현입니다.
@MainActor
final class LocalOnlyRunSync: RunSyncing {
    nonisolated init() {}
    var onJourney: (@MainActor (WatchJourney) -> Void)?
    func activate() {}
    func send(_ runs: [RunSummary]) {}
}
