import Foundation
import HealthKit
import os

/// HealthKit 워크아웃 미러링으로 구현한 워치 연결.
///
/// 시뮬레이터에서는 워치 앱 깨우기와 미러링이 동작하지 않아 실기기(iPhone + Apple Watch)에서만 확인할 수 있습니다.
/// 시뮬레이터에서는 `requestWatchStart()`가 `false`를 돌려주고, iPhone이 직접 재는 흐름으로 넘어갑니다.
@MainActor
final class HealthKitWatchRunLink: NSObject, WatchRunLinking {
    var onStatus: ((RunLinkStatus) -> Void)?
    var onRemoteEnd: (() -> Void)?

    /// 워치 앱이 깨어나기를 기다리는 최대 시간(초).
    private static let launchTimeout: TimeInterval = 6

    private let store = HKHealthStore()
    /// 워치의 운동 세션을 비춘 것. 이걸 통해 메시지를 주고받습니다.
    private var mirroredSession: HKWorkoutSession?

    func activate() {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        // 워치가 미러링을 시작하면 시스템이 이 앱을 (백그라운드에서라도) 깨워 여기로 세션을 넘겨줍니다.
        store.workoutSessionMirroringStartHandler = { [weak self] session in
            Task { @MainActor in self?.adopt(session) }
        }
    }

    func requestWatchStart() async -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else { return false }
        switch await launchWatchApp() {
        case .launched:
            return true
        case .failed(let error):
            Self.log.info("워치 앱을 깨우지 못함: \(String(describing: error), privacy: .public)")
            // 건강 권한이 없어서 실패한 경우에만 권한을 묻고 한 번 더 시도합니다.
            // 워치가 없는 사용자에게는 건강 권한을 물을 이유가 없으므로 그 밖의 실패는 그대로 끝냅니다.
            guard Self.isAuthorizationError(error), await requestAuthorization() else { return false }
            if case .launched = await launchWatchApp() { return true }
            return false
        }
    }

    private enum LaunchOutcome {
        case launched
        /// 실패. 시간 초과면 `error`가 없습니다.
        case failed(Error?)
    }

    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "RunMate", category: "WatchRunLink")

    private static func isAuthorizationError(_ error: Error?) -> Bool {
        guard let error = error as? HKError else { return false }
        return error.code == .errorAuthorizationNotDetermined || error.code == .errorAuthorizationDenied
    }

    func send(_ command: RunLinkCommand) {
        guard let mirroredSession, let data = RunLinkCodec.encode(.command(command)) else { return }
        mirroredSession.sendToRemoteWorkoutSession(data: data) { _, _ in
            // 전달에 실패하면 워치 상태가 바뀌지 않고, 다음 상태 메시지가 화면을 원래대로 돌려놓습니다.
        }
    }

    private func adopt(_ session: HKWorkoutSession) {
        mirroredSession = session
        session.delegate = self
    }

    private func launchWatchApp() async -> LaunchOutcome {
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .running
        configuration.locationType = .outdoor
        let store = store
        return await withCheckedContinuation { continuation in
            // 워치가 멀리 있으면 응답이 한참 안 올 수 있어, 먼저 온 쪽(응답·시간 초과)만 받습니다.
            let once = OnceFlag()
            store.startWatchApp(with: configuration) { success, error in
                if once.claim() { continuation.resume(returning: success ? .launched : .failed(error)) }
            }
            Task {
                try? await Task.sleep(for: .seconds(Self.launchTimeout))
                if once.claim() { continuation.resume(returning: .failed(nil)) }
            }
        }
    }

    private func requestAuthorization() async -> Bool {
        let workout = HKObjectType.workoutType()
        guard store.authorizationStatus(for: workout) == .notDetermined else { return false }
        do {
            try await store.requestAuthorization(toShare: [workout], read: [workout])
            return store.authorizationStatus(for: workout) == .sharingAuthorized
        } catch {
            return false
        }
    }

    private func receive(_ messages: [RunLinkMessage]) {
        for message in messages {
            if case .status(let status) = message { onStatus?(status) }
        }
    }

    private func sessionDidEnd(_ session: HKWorkoutSession) {
        guard session === mirroredSession else { return }
        mirroredSession = nil
        onRemoteEnd?()
    }
}

extension HealthKitWatchRunLink: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(
        _ workoutSession: HKWorkoutSession,
        didChangeTo toState: HKWorkoutSessionState,
        from fromState: HKWorkoutSessionState,
        date: Date
    ) {
        guard toState == .ended else { return }
        Task { @MainActor in self.sessionDidEnd(workoutSession) }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        Task { @MainActor in self.sessionDidEnd(workoutSession) }
    }

    nonisolated func workoutSession(
        _ workoutSession: HKWorkoutSession,
        didReceiveDataFromRemoteWorkoutSession data: [Data]
    ) {
        let messages = data.compactMap(RunLinkCodec.decode)
        Task { @MainActor in self.receive(messages) }
    }

    nonisolated func workoutSession(
        _ workoutSession: HKWorkoutSession,
        didDisconnectFromRemoteDeviceWithError error: Error?
    ) {
        // 워치는 혼자서 계속 재고, 다시 가까워지면 미러링을 새로 엽니다. iPhone 화면의 시계는 그대로 흐르게 둡니다.
    }
}

/// 여러 곳에서 동시에 불러도 처음 한 번만 `true`를 돌려주는 깃발.
private final class OnceFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var claimed = false

    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if claimed { return false }
        claimed = true
        return true
    }
}
