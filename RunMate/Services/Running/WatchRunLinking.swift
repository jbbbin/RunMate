import Foundation

/// 워치 앱과의 연결입니다. "같이 시작" 신호와 러닝 중 상태를 주고받습니다.
///
/// - iPhone에서 시작: `requestWatchStart()`가 워치 앱을 깨워 러닝을 시작시킵니다.
/// - 워치에서 시작: 워치가 미러링을 열면 iPhone 앱이 (꺼져 있었더라도) 깨어나고 `onStatus`가 불립니다.
///
/// 방·기록 같은 서버 데이터는 여기로 다니지 않습니다. 러닝 한 번의 실시간 상태만 다룹니다.
@MainActor
protocol WatchRunLinking: AnyObject {
    /// 워치가 상태를 보낼 때마다 불립니다.
    var onStatus: ((RunLinkStatus) -> Void)? { get set }
    /// 워치 쪽 운동 세션이 끝났을 때 불립니다. 마지막 상태 메시지를 놓쳤을 때를 대비한 신호입니다.
    var onRemoteEnd: (() -> Void)? { get set }
    /// 앱이 켜질 때 한 번 부릅니다. 워치가 먼저 시작한 러닝을 받을 준비를 합니다.
    func activate()
    /// 워치 앱을 깨워 러닝을 시작하게 합니다. 워치가 받았으면 `true`, 워치가 없거나 응답이 없으면 `false`.
    func requestWatchStart() async -> Bool
    /// iPhone에서 누른 버튼을 워치로 보냅니다.
    func send(_ command: RunLinkCommand)
}

/// 워치와 연결하지 않는 구현. 미리보기와 데모 실행에서 씁니다.
@MainActor
final class NoWatchRunLink: WatchRunLinking {
    var onStatus: ((RunLinkStatus) -> Void)?
    var onRemoteEnd: (() -> Void)?
    func activate() {}
    func requestWatchStart() async -> Bool { false }
    func send(_ command: RunLinkCommand) {}
}
