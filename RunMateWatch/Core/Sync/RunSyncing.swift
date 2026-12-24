import Foundation
import WatchConnectivity

/// 워치 ↔ iPhone 동기화의 경계입니다. 앱에서는 `PhoneRunSync`, 프리뷰와 데모에서는 `LocalOnlyRunSync`를 씁니다.
@MainActor
protocol RunSyncing: AnyObject {
    /// iPhone이 핀한 방의 거리를 알려 올 때마다 불립니다. 워치 앱을 켤 때 마지막으로 받은 값도 한 번 들어옵니다.
    var onJourney: (@MainActor (WatchJourney) -> Void)? { get set }
    /// 받을 준비를 합니다. `onJourney`를 정한 뒤에 부르고, 여러 번 불러도 괜찮습니다.
    func activate()
    /// 러닝이 끝나 로컬 저장까지 마친 뒤 호출됩니다. (거리 0 러닝은 전달되지 않습니다.)
    ///
    /// iPhone과 연결된 채로 달린 러닝은 iPhone이 이미 기록했으므로 지금은 아무 일도 하지 않습니다.
    /// 워치만으로 달린 기록을 나중에 보내려면 여기서 `transferUserInfo`로 `RunSummary`를 보내면 됩니다.
    func runDidFinish(_ summary: RunSummary) async
}

/// WatchConnectivity로 iPhone 앱의 소식을 받는 실제 구현입니다.
@MainActor
final class PhoneRunSync: NSObject, RunSyncing {
    var onJourney: (@MainActor (WatchJourney) -> Void)?

    func activate() {
        guard WCSession.isSupported(), WCSession.default.activationState != .activated else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func runDidFinish(_ summary: RunSummary) async {}

    /// 콜백은 임의 큐에서 오므로 값만 꺼내 메인 액터로 넘깁니다.
    nonisolated private func deliver(_ context: [String: Any]) {
        guard let journey = WatchJourney(context: context) else { return }
        Task { @MainActor in self.onJourney?(journey) }
    }
}

extension PhoneRunSync: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?
    ) {
        deliver(session.receivedApplicationContext)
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
    func runDidFinish(_ summary: RunSummary) async {}
}
