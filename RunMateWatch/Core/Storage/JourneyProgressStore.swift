import Foundation

/// 워치가 기억하는 여정 거리와 러닝 기록의 저장소입니다.
/// 거리의 기준은 iPhone의 핀한 방이고, `RunSyncing`이 받아 온 값을 `receive`로 반영합니다. (`WatchJourneyProgress` 참고)
@MainActor
protocol JourneyProgressStore: AnyObject {
    /// 지금까지 여정에 쌓인 거리.
    var progress: WatchJourneyProgress { get }
    /// 워치에서 끝낸 러닝 기록(오래된 순).
    var records: [RunSummary] { get }
    /// iPhone이 알려 준 방의 거리로 맞춥니다.
    func receive(_ journey: WatchJourney)
    /// 기록을 추가하고 여정 거리에 반영합니다.
    /// - Parameter start: 이 러닝을 시작할 때의 여정 거리.
    func add(_ record: RunSummary, startedFrom start: WatchJourneyProgress)
    /// 여정 거리와 기록을 모두 지웁니다.
    func reset()
}

/// `UserDefaults`에 JSON 한 덩어리로 저장하는 기본 구현입니다.
@MainActor
final class UserDefaultsJourneyProgressStore: JourneyProgressStore {
    private static let storageKey = "RunMateWatch.journeyProgress.v1"
    /// UserDefaults가 커지지 않도록 최근 기록만 보관합니다. 여정 거리는 별도 값이라 영향받지 않습니다.
    private static let maxStoredRecords = 200

    private(set) var progress: WatchJourneyProgress
    private(set) var records: [RunSummary]
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.storageKey),
           let saved = try? JSONDecoder().decode(SavedState.self, from: data) {
            progress = WatchJourneyProgress(meters: saved.journeyDistanceMeters, received: saved.received)
            records = saved.records
        } else {
            progress = WatchJourneyProgress()
            records = []
        }
    }

    func receive(_ journey: WatchJourney) {
        progress.receive(journey)
        persist()
    }

    func add(_ record: RunSummary, startedFrom start: WatchJourneyProgress) {
        records.append(record)
        if records.count > Self.maxStoredRecords {
            records.removeFirst(records.count - Self.maxStoredRecords)
        }
        progress.finishRun(startedFrom: start, runMeters: record.distanceMeters)
        persist()
    }

    func reset() {
        progress = WatchJourneyProgress()
        records = []
        defaults.removeObject(forKey: Self.storageKey)
    }

    private func persist() {
        let state = SavedState(journeyDistanceMeters: progress.meters, received: progress.received, records: records)
        guard let data = try? JSONEncoder().encode(state) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }

    private struct SavedState: Codable {
        let journeyDistanceMeters: Double
        let received: WatchJourney?
        let records: [RunSummary]
    }
}

/// 디스크에 쓰지 않는 구현입니다. SwiftUI 프리뷰와 테스트용.
@MainActor
final class InMemoryJourneyProgressStore: JourneyProgressStore {
    private(set) var progress: WatchJourneyProgress
    private(set) var records: [RunSummary] = []

    init(journeyDistanceMeters: Double = 0) {
        progress = WatchJourneyProgress(meters: journeyDistanceMeters)
    }

    func receive(_ journey: WatchJourney) {
        progress.receive(journey)
    }

    func add(_ record: RunSummary, startedFrom start: WatchJourneyProgress) {
        records.append(record)
        progress.finishRun(startedFrom: start, runMeters: record.distanceMeters)
    }

    func reset() {
        progress = WatchJourneyProgress()
        records = []
    }
}
