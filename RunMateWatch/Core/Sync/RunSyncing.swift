import Foundation

/// 워치 ↔ iOS(방/서버) 동기화가 끼어들 자리입니다. 지금은 `LocalOnlyRunSync`만 씁니다.
///
/// WatchConnectivity 연결 방법(추후):
/// 1. `WCSession`을 감싼 `final class PhoneRunSync: NSObject, RunSyncing, WCSessionDelegate`를 만들고
///    `RunSession.live()`에서 `LocalOnlyRunSync()` 대신 주입합니다. 다른 Core 코드는 건드리지 않습니다.
/// 2. `runDidFinish`에서는 `transferUserInfo`로 `RunSummary`(Codable, `id`가 중복 방지 키)를 보냅니다.
///    폰이 꺼져 있어도 큐에 남으므로 재전송 로직이 필요 없습니다.
/// 3. `fetchBaseJourneyDistanceMeters`는 폰이 `updateApplicationContext`로 내려준 핀 고정 방의
///    `completedDistanceMeters`를 돌려줍니다. 아직 못 받았거나, 폰이 확인하지 않은 워치 기록이 남아 있으면 nil.
/// 4. 델리게이트 콜백은 임의 큐에서 오므로 값만 꺼내 `@MainActor`로 넘깁니다.
@MainActor
protocol RunSyncing: AnyObject {
    /// 러닝 시작 전에 쓸 기준 누적 거리(m). nil이면 워치 로컬 저장소 값을 그대로 씁니다.
    /// START 직후에 대기하므로 네트워크를 기다리지 말고 캐시된 값을 바로 돌려줘야 합니다.
    func fetchBaseJourneyDistanceMeters() async -> Double?
    /// 러닝이 끝나 로컬 저장까지 마친 뒤 호출됩니다. (거리 0 러닝은 전달되지 않습니다.)
    func runDidFinish(_ summary: RunSummary) async
}

/// 동기화 없이 워치 로컬 데이터만 쓰는 기본 구현입니다.
@MainActor
final class LocalOnlyRunSync: RunSyncing {
    nonisolated init() {}
    func fetchBaseJourneyDistanceMeters() async -> Double? { nil }
    func runDidFinish(_ summary: RunSummary) async {}
}
