import Foundation

/// 센서 없이 동작하는 가짜 측정기입니다. SwiftUI 프리뷰, 시뮬레이터 데모, 테스트에 씁니다.
///
/// 거리와 심박은 "시뮬레이션 경과 시간"만으로 정해지는 결정적 값입니다(난수 없음).
/// `speedMultiplier`는 시뮬레이션 시계를 빨리 감습니다. 900이면 실제 1초에 15분(≈2.5km)이 흘러
/// 12초쯤에 서울→수원(30km)에 도착합니다. 시간·거리·페이스가 함께 빨라지므로 서로 어긋나지 않습니다.
@MainActor
final class SimulatedWorkoutProvider: WorkoutProvider {
    var onEvent: (@MainActor (WorkoutEvent) -> Void)?
    var finalCompanionMessage: (@MainActor (WorkoutResult) -> Data?)?
    /// iPhone으로 보냈을 데이터를 순서대로 모아 둡니다. 실제로 보내지는 않으며 테스트에서 확인하는 용도입니다.
    private(set) var sentToCompanion: [Data] = []

    private enum State { case idle, prepared, running, paused, stopped }

    private let speedMultiplier: Double
    private let metersPerSecond: Double
    private let tickInterval: TimeInterval
    private let advancesAutomatically: Bool
    private let prepareError: WorkoutError?

    private var state: State = .idle
    /// 시뮬레이션 경과 시간(초). 일시정지 중에는 늘지 않습니다.
    private var simulatedElapsed: TimeInterval = 0
    /// `simulatedElapsed`를 마지막으로 반영한 실제 시각. 자동 진행 + 측정 중일 때만 값이 있습니다.
    private var anchor: Date?
    private var ticker: Task<Void, Never>?
    private var heartRateSum: Double = 0
    private var heartRateCount = 0

    /// - Parameters:
    ///   - speedMultiplier: 시뮬레이션 시계 배속. 1이면 실시간.
    ///   - paceSecondsPerKilometer: 가짜 러너의 페이스. 기본 6'00"/km.
    ///   - tickInterval: 값을 갱신하는 실제 주기(초).
    ///   - advancesAutomatically: false면 시계가 저절로 흐르지 않고 `advance(bySimulatedSeconds:)`로만 진행합니다(테스트용).
    ///   - prepareError: 값을 주면 `prepare()`가 그 오류로 실패합니다(권한 거부 화면 확인용).
    init(
        speedMultiplier: Double = 1,
        paceSecondsPerKilometer: Double = 360,
        tickInterval: TimeInterval = 0.25,
        advancesAutomatically: Bool = true,
        prepareError: WorkoutError? = nil
    ) {
        self.speedMultiplier = max(speedMultiplier, 0)
        self.metersPerSecond = 1_000 / max(paceSecondsPerKilometer, 1)
        self.tickInterval = max(tickInterval, 0.05)
        self.advancesAutomatically = advancesAutomatically
        self.prepareError = prepareError
    }

    // MARK: WorkoutProvider

    func prepare() async throws {
        if let prepareError { throw prepareError }
        if state == .idle { state = .prepared }
    }

    func start() async throws {
        try await prepare()
        guard state == .prepared else { return }
        begin(elapsed: 0, paused: false)
        onEvent?(.stateChanged(.running))
    }

    func pause() {
        guard state == .running else { return }
        settle()
        state = .paused
        anchor = nil
        onEvent?(.stateChanged(.paused))
    }

    func resume() {
        guard state == .paused else { return }
        state = .running
        anchor = advancesAutomatically ? Date() : nil
        onEvent?(.stateChanged(.running))
    }

    func end() async throws -> WorkoutResult {
        guard state == .running || state == .paused || state == .stopped else {
            throw WorkoutError.sessionFailed("진행 중인 운동이 없습니다.")
        }
        settle()
        stopTicker()
        state = .idle
        let finishedAt = Date()
        let result = WorkoutResult(
            distanceMeters: distance(at: simulatedElapsed),
            duration: simulatedElapsed,
            // 배속 중에는 시뮬레이션 시간이 실제보다 길므로, 시작 시각을 과거로 당겨 기록이 모순되지 않게 합니다.
            startedAt: finishedAt.addingTimeInterval(-simulatedElapsed),
            finishedAt: finishedAt,
            averageHeartRate: heartRateCount > 0 ? heartRateSum / Double(heartRateCount) : nil
        )
        if let data = finalCompanionMessage?(result) { sentToCompanion.append(data) }
        return result
    }

    func sendToCompanion(_ data: Data) {
        guard state != .idle else { return }
        sentToCompanion.append(data)
    }

    /// iPhone 앱이 데이터를 보낸 것처럼 흉내 냅니다(테스트용).
    func simulateCompanionData(_ data: Data) {
        onEvent?(.companionData(data))
    }

    func discard() {
        guard state == .prepared else { return }
        state = .idle
    }

    func elapsedTime(at date: Date) -> TimeInterval {
        guard state == .running, let anchor else { return simulatedElapsed }
        return simulatedElapsed + max(date.timeIntervalSince(anchor), 0) * speedMultiplier
    }

    // MARK: 테스트·프리뷰용 조작

    /// 시뮬레이션 시계를 직접 진행시키고 거리·심박 이벤트를 냅니다. 측정 중이 아닐 때는 무시됩니다.
    func advance(bySimulatedSeconds seconds: TimeInterval) {
        guard state == .running, seconds > 0 else { return }
        simulatedElapsed += seconds
        let bpm = heartRate(at: simulatedElapsed)
        heartRateSum += bpm
        heartRateCount += 1
        onEvent?(.distance(meters: distance(at: simulatedElapsed)))
        onEvent?(.heartRate(bpm: bpm))
    }

    /// 시스템이 세션을 끝낸 상황을 흉내 냅니다(다른 운동 앱이 시작된 경우 등).
    func simulateExternalStop() {
        guard state == .running || state == .paused else { return }
        settle()
        stopTicker()
        state = .stopped
        onEvent?(.stateChanged(.stopped))
    }

    /// 측정 도중 세션 오류가 난 상황을 흉내 냅니다.
    func simulateFailure(_ error: WorkoutError = .sessionFailed("simulated")) {
        guard state == .running || state == .paused else { return }
        onEvent?(.failed(error))
    }

    /// 프리뷰용: 이미 `elapsed`초만큼 달린 상태로 바로 들어갑니다. 이벤트는 다음 틱부터 나갑니다.
    func begin(elapsed: TimeInterval, paused: Bool) {
        stopTicker()
        simulatedElapsed = max(elapsed, 0)
        heartRateSum = 0
        heartRateCount = 0
        state = paused ? .paused : .running
        anchor = (!paused && advancesAutomatically) ? Date() : nil
        startTickerIfNeeded()
    }

    /// 시뮬레이션 경과 시간 → 누적 거리(m). 등속입니다.
    func distance(at elapsed: TimeInterval) -> Double {
        max(elapsed, 0) * metersPerSecond
    }

    /// 시뮬레이션 경과 시간 → 심박(bpm). 92에서 출발해 150 근처로 올라간 뒤 ±4로 완만히 흔들립니다.
    func heartRate(at elapsed: TimeInterval) -> Double {
        150 - 58 * exp(-max(elapsed, 0) / 90) + 4 * sin(elapsed / 7)
    }

    // MARK: 내부

    /// 실제 시각 기준으로 밀린 시뮬레이션 시간을 반영합니다.
    private func settle(now: Date = Date()) {
        guard state == .running, let anchor else { return }
        self.anchor = now
        advance(bySimulatedSeconds: now.timeIntervalSince(anchor) * speedMultiplier)
    }

    private func startTickerIfNeeded() {
        guard advancesAutomatically, ticker == nil else { return }
        let interval = UInt64(tickInterval * 1_000_000_000)
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: interval)
                guard !Task.isCancelled, let self else { return }
                self.settle()
            }
        }
    }

    private func stopTicker() {
        ticker?.cancel()
        ticker = nil
        anchor = nil
    }
}
