import Foundation

/// 워치 단독 사용을 위한 여정 진행 저장소입니다.
/// iOS에서는 "방(JourneyRoom)"이 `completedDistanceMeters`를 소유합니다. 동기화가 붙으면
/// 이 프로토콜 구현을 방 데이터 기반으로 바꾸거나, `RunSyncing`이 `replaceJourneyDistance`로 값을 덮어씁니다.
@MainActor
protocol JourneyProgressStore: AnyObject {
    /// 지금까지 여정에 쌓인 누적 거리(m).
    var journeyDistanceMeters: Double { get }
    /// 워치에서 끝낸 러닝 기록(오래된 순).
    var records: [RunSummary] { get }
    /// 기록을 추가하고 그 거리만큼 누적 거리를 늘립니다.
    func add(_ record: RunSummary)
    /// 누적 거리를 외부 값(예: iOS 방의 completedDistanceMeters)으로 교체합니다.
    func replaceJourneyDistance(meters: Double)
    /// 누적 거리와 기록을 모두 지웁니다.
    func reset()
}

/// `UserDefaults`에 JSON 한 덩어리로 저장하는 기본 구현입니다.
@MainActor
final class UserDefaultsJourneyProgressStore: JourneyProgressStore {
    private static let storageKey = "RunMateWatch.journeyProgress.v1"
    /// UserDefaults가 커지지 않도록 최근 기록만 보관합니다. 누적 거리는 별도 값이라 영향받지 않습니다.
    private static let maxStoredRecords = 200

    private(set) var journeyDistanceMeters: Double
    private(set) var records: [RunSummary]
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.storageKey),
           let saved = try? JSONDecoder().decode(SavedState.self, from: data),
           saved.journeyDistanceMeters.isFinite, saved.journeyDistanceMeters >= 0 {
            journeyDistanceMeters = saved.journeyDistanceMeters
            records = saved.records
        } else {
            journeyDistanceMeters = 0
            records = []
        }
    }

    func add(_ record: RunSummary) {
        records.append(record)
        if records.count > Self.maxStoredRecords {
            records.removeFirst(records.count - Self.maxStoredRecords)
        }
        if record.distanceMeters.isFinite, record.distanceMeters > 0 {
            journeyDistanceMeters += record.distanceMeters
        }
        persist()
    }

    func replaceJourneyDistance(meters: Double) {
        guard meters.isFinite, meters >= 0 else { return }
        journeyDistanceMeters = meters
        persist()
    }

    func reset() {
        journeyDistanceMeters = 0
        records = []
        defaults.removeObject(forKey: Self.storageKey)
    }

    private func persist() {
        let state = SavedState(journeyDistanceMeters: journeyDistanceMeters, records: records)
        guard let data = try? JSONEncoder().encode(state) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }

    private struct SavedState: Codable {
        let journeyDistanceMeters: Double
        let records: [RunSummary]
    }
}

/// 디스크에 쓰지 않는 구현입니다. SwiftUI 프리뷰와 테스트용.
@MainActor
final class InMemoryJourneyProgressStore: JourneyProgressStore {
    private(set) var journeyDistanceMeters: Double
    private(set) var records: [RunSummary]

    init(journeyDistanceMeters: Double = 0, records: [RunSummary] = []) {
        self.journeyDistanceMeters = max(journeyDistanceMeters, 0)
        self.records = records
    }

    func add(_ record: RunSummary) {
        records.append(record)
        if record.distanceMeters.isFinite, record.distanceMeters > 0 {
            journeyDistanceMeters += record.distanceMeters
        }
    }

    func replaceJourneyDistance(meters: Double) {
        guard meters.isFinite, meters >= 0 else { return }
        journeyDistanceMeters = meters
    }

    func reset() {
        journeyDistanceMeters = 0
        records = []
    }
}
