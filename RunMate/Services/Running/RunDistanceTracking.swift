import Foundation

/// iPhone이 직접 달린 거리를 재는 쪽입니다. 워치가 재는 러닝에서는 쓰지 않습니다.
///
/// 실제 구현은 GPS(`LocationRunTracker`)이고, 미리보기·데모에서는 `SimulatedRunTracker`로 바꿔 끼웁니다.
@MainActor
protocol RunDistanceTracking: AnyObject {
    /// 누적 거리(m)가 바뀔 때마다 불립니다.
    var onDistance: ((Double) -> Void)? { get set }
    /// 권한을 확인하고, 필요하면 사용자에게 묻습니다. 잴 수 있으면 `true`.
    func prepare() async -> Bool
    /// `meters`부터 이어서 재기 시작합니다. 새 러닝이면 0입니다.
    func start(from meters: Double)
    func pause()
    func resume()
    func stop()
}

/// 실제로 달리지 않아도 거리가 늘어나는 가짜 측정기. 미리보기와 데모 실행(`-RunMateDemoRun`)에서 씁니다.
@MainActor
final class SimulatedRunTracker: RunDistanceTracking {
    var onDistance: ((Double) -> Void)?

    private let metersPerSecond: Double
    private var distanceMeters: Double = 0
    private var ticker: Task<Void, Never>?

    /// - Parameter metersPerSecond: 초당 늘어나는 거리. 기본값은 가벼운 조깅 속도(약 6분/km).
    init(metersPerSecond: Double = 2.8) {
        self.metersPerSecond = metersPerSecond
    }

    func prepare() async -> Bool { true }

    func start(from meters: Double) {
        distanceMeters = meters
        resume()
    }

    func pause() {
        ticker?.cancel()
        ticker = nil
    }

    func resume() {
        guard ticker == nil else { return }
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled, let self else { return }
                self.distanceMeters += self.metersPerSecond * 0.25
                self.onDistance?(self.distanceMeters)
            }
        }
    }

    func stop() { pause() }
}
