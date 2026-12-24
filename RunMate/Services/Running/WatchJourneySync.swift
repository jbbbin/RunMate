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
///
/// 화면이 아니라 여기서 지켜보므로, 워치로 시작한 러닝이 iPhone 화면을 켜지 않은 채 끝나도 새 거리가 전해집니다.
@MainActor
final class WatchJourneySync {
    private let rooms: RoomStore
    private let channel: WatchJourneyChannel
    private var lastSent: WatchJourney?

    init(rooms: RoomStore, channel: WatchJourneyChannel) {
        self.rooms = rooms
        self.channel = channel
        observe()
    }

    private func observe() {
        let journey = withObservationTracking {
            rooms.pinnedRoom.map { WatchJourney(roomID: $0.id, totalMeters: $0.totalDistanceMeters) }
        } onChange: { [weak self] in
            // 값이 바뀌기 직전에 불리므로, 바뀐 뒤에 다시 읽습니다.
            Task { @MainActor in self?.observe() }
        }
        guard let journey, journey != lastSent else { return }
        lastSent = journey
        channel.send(journey)
    }
}

/// WatchConnectivity로 보내는 실제 통로. 마지막 값 하나만 남겨 두므로, 워치가 꺼져 있어도 다음에 켜질 때 전해집니다.
@MainActor
final class PhoneWatchJourneyChannel: NSObject, WatchJourneyChannel {
    private var latest: WatchJourney?
    /// 시스템은 바로 전과 똑같은 내용이면 보내지 않습니다. 워치 앱을 새로 설치한 뒤에도 전해지도록 앱을 켤 때마다 바뀌는 값을 넣습니다.
    private let launchID = UUID().uuidString
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "RunMate", category: "WatchJourney")

    override init() {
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
        guard let latest, WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        do {
            try session.updateApplicationContext(latest.context.merging(["launch": launchID]) { value, _ in value })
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

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    /// 다른 워치로 바꿔 찼을 때. 새 워치와 다시 연결합니다.
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        WCSession.default.activate()
    }
}
