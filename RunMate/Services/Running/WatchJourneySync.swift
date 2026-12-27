import Foundation
import Observation
import os
import WatchConnectivity

/// 핀한 방의 거리를 워치로 보내는 통로. 테스트에서는 가짜로 바꿉니다.
@MainActor
protocol WatchJourneyChannel: AnyObject {
    func send(_ journey: WatchJourney)
}

/// 핀한 방이나 그 방의 거리가 바뀔 때마다 워치에 알려, 워치가 같은 도시를 보여 주게 합니다.
/// 어떤 워치 러닝을 이미 기록했는지도 함께 알려, 워치가 같은 거리를 두 번 더하지 않게 합니다.
///
/// 화면이 아니라 여기서 지켜보므로, 워치로 시작한 러닝이 iPhone 화면을 켜지 않은 채 끝나도 새 거리가 전해집니다.
@MainActor
final class WatchJourneySync {
    private let rooms: RoomStore
    private let records: RunRecordStore
    private let channel: WatchJourneyChannel
    private var lastSent: WatchJourney?

    init(rooms: RoomStore, records: RunRecordStore, channel: WatchJourneyChannel) {
        self.rooms = rooms
        self.records = records
        self.channel = channel
        observe()
    }

    private func observe() {
        let journey = withObservationTracking {
            rooms.pinnedRoom.map {
                WatchJourney(
                    roomID: $0.id, totalMeters: $0.totalDistanceMeters,
                    roomIDs: rooms.rooms.map(\.id), recordedRunIDs: records.recordedWatchRunIDs
                )
            }
        } onChange: { [weak self] in
            // 값이 바뀌기 직전에 불리므로, 바뀐 뒤에 다시 읽습니다.
            Task { @MainActor in self?.observe() }
        }
        guard let journey, journey != lastSent else { return }
        lastSent = journey
        channel.send(journey)
    }
}

/// WatchConnectivity로 주고받는 실제 통로.
///
/// - 보내기: 마지막 값 하나만 남겨 두므로, 워치가 꺼져 있어도 다음에 켜질 때 전해집니다.
/// - 받기: 워치가 갖고 있던 러닝이 도착하면 하나씩 `onRun`을 부릅니다. 이 앱이 꺼져 있었다면 다음에 켜질 때 받습니다.
@MainActor
final class PhoneWatchJourneyChannel: NSObject, WatchJourneyChannel {
    private let onRun: @MainActor (RunSummary) -> Void
    private var latest: WatchJourney?
    /// 시스템은 바로 전과 똑같은 내용이면 보내지 않습니다. 워치 앱을 새로 설치한 뒤에도 전해지도록 앱을 켤 때마다 바뀌는 값을 넣습니다.
    private let launchID = UUID().uuidString
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "RunMate", category: "WatchJourney")

    init(onRun: @escaping @MainActor (RunSummary) -> Void) {
        self.onRun = onRun
        super.init()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func send(_ journey: WatchJourney) {
        latest = journey
        flush()
    }

    /// 워치가 준비되어 있으면 마지막 값을 보냅니다. 아니면 준비됐다는 소식이 올 때 다시 불립니다.
    private func flush() {
        guard let latest, WCSession.isSupported(), let context = WatchPayload.encode(latest) else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        do {
            try session.updateApplicationContext(context.merging(["launch": launchID]) { value, _ in value })
        } catch {
            Self.log.error("워치에 방 거리를 보내지 못함: \(error.localizedDescription, privacy: .public)")
        }
    }
}

extension PhoneWatchJourneyChannel: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?
    ) {
        Task { @MainActor in self.flush() }
    }

    /// 워치를 연결하거나 워치 앱을 설치했을 때.
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.flush() }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        guard let runs = WatchPayload.decode([RunSummary].self, from: context) else { return }
        // 저장하기 전에 앱이 꺼져도, 기록했다는 답을 받지 못한 워치가 다음에 다시 보냅니다.
        Task { @MainActor in runs.forEach { self.onRun($0) } }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    /// 다른 워치로 바꿔 찼을 때. 새 워치와 다시 연결합니다.
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        WCSession.default.activate()
    }
}
