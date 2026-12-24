import Foundation

/// 여정 위의 한 지점입니다. 누적 거리가 `cumulativeMeters`에 닿으면 도착한 것으로 봅니다.
/// 도시 이름과 거리는 iPhone 앱과 함께 쓰는 `JourneyLocation`(RunMateShared)에서 가져옵니다.
struct JourneyCheckpoint: Identifiable, Hashable, Sendable {
    /// 도시면 `JourneyLocation.rawValue`(seoul, suwon, …), 마지막 완주 지점이면 "finish".
    let id: String
    /// 이름. 예: "수원", "완주"
    let name: String
    /// 도착 축하 화면 타이틀. 예: "수원 도착!"
    let arrivalTitle: String
    /// 서울 출발점부터의 누적 거리(m).
    let cumulativeMeters: Double
    /// 러닝 배경 이미지 에셋 이름.
    let backgroundAssetName: String

    fileprivate init(_ location: JourneyLocation) {
        id = location.rawValue
        name = location.name
        arrivalTitle = "\(location.name) 도착!"
        cumulativeMeters = location.cumulativeMeters
        backgroundAssetName = Self.assetName(for: location)
    }

    /// 마지막 도시 다음의 완주 지점. 배경은 마지막 도시 그대로 둡니다.
    fileprivate static let finish = JourneyCheckpoint(
        id: "finish",
        name: JourneyLocation.finishName,
        arrivalTitle: "\(JourneyLocation.finishName)!",
        cumulativeMeters: JourneyLocation.finishMeters,
        backgroundAssetName: assetName(for: .antarctica)
    )

    private init(id: String, name: String, arrivalTitle: String, cumulativeMeters: Double, backgroundAssetName: String) {
        self.id = id
        self.name = name
        self.arrivalTitle = arrivalTitle
        self.cumulativeMeters = cumulativeMeters
        self.backgroundAssetName = backgroundAssetName
    }

    private static func assetName(for location: JourneyLocation) -> String {
        switch location {
        case .seoul: "JourneySeoul"
        case .suwon: "JourneySuwon"
        case .jeonju: "JourneyJeonju"
        case .busan: "JourneyBusan"
        case .jeju: "JourneyJeju"
        case .sahara: "JourneySahara"
        case .machuPicchu: "JourneyMachuPicchu"
        case .pamukkale: "JourneyPamukkale"
        case .pinkSandBeach: "JourneyPinkSandBeach"
        case .uyuni: "JourneyUyuni"
        case .iceland: "JourneyIceland"
        case .antarctica: "JourneyAntarctica"
        }
    }
}

/// 여정 경로와, 거리 → 위치 계산을 담당하는 순수 함수 모음입니다.
enum JourneyRoute {
    /// 누적 거리를 여정 위의 위치로 환산한 결과입니다.
    struct Position: Equatable, Sendable {
        /// 계산에 쓴 누적 거리(m). 음수·NaN은 0으로 보정됩니다.
        let totalMeters: Double
        /// 가장 최근에 도착한 체크포인트. 배경은 `current.backgroundAssetName`을 씁니다.
        let current: JourneyCheckpoint
        /// 다음 목적지. 완주했으면 nil.
        let next: JourneyCheckpoint?
        /// 현재 구간(current → next) 진행률 0…1. 여정이 끝났으면 1.
        let segmentProgress: Double
        /// 다음 체크포인트까지 남은 거리(m). 여정이 끝났으면 0.
        let remainingMeters: Double
    }

    /// 지나는 순서대로 놓은 체크포인트. 거리를 바꿀 때는 `JourneyLocation`만 고치면 iPhone과 워치에 함께 반영됩니다.
    static let checkpoints: [JourneyCheckpoint] = JourneyLocation.allCases.map(JourneyCheckpoint.init) + [.finish]

    /// 출발점(서울).
    static var start: JourneyCheckpoint { checkpoints[0] }

    /// 누적 거리에서 가장 최근에 도착한 체크포인트의 인덱스. 경계값은 도착으로 칩니다(10,000m → 수원).
    static func currentIndex(atTotalMeters meters: Double) -> Int {
        let total = sanitized(meters)
        return checkpoints.lastIndex { $0.cumulativeMeters <= total } ?? 0
    }

    /// 누적 거리 → 현재/다음 체크포인트, 구간 진행률, 남은 거리.
    static func position(atTotalMeters meters: Double) -> Position {
        let total = sanitized(meters)
        let index = currentIndex(atTotalMeters: total)
        let current = checkpoints[index]
        guard index + 1 < checkpoints.count else {
            return Position(totalMeters: total, current: current, next: nil, segmentProgress: 1, remainingMeters: 0)
        }
        let next = checkpoints[index + 1]
        let segment = next.cumulativeMeters - current.cumulativeMeters
        let progress = segment > 0 ? (total - current.cumulativeMeters) / segment : 1
        return Position(
            totalMeters: total,
            current: current,
            next: next,
            segmentProgress: min(max(progress, 0), 1),
            remainingMeters: max(next.cumulativeMeters - total, 0)
        )
    }

    /// `index`번째 체크포인트 이후로 `meters`까지 새로 도착한 체크포인트들(경로 순서).
    /// 한 번에 여러 곳을 지나도 빠짐없이 돌려줍니다.
    static func checkpointsReached(afterIndex index: Int, atTotalMeters meters: Double) -> [JourneyCheckpoint] {
        let reachedIndex = currentIndex(atTotalMeters: meters)
        guard reachedIndex > index else { return [] }
        return Array(checkpoints[(max(index, -1) + 1)...reachedIndex])
    }

    private static func sanitized(_ meters: Double) -> Double {
        meters.isFinite ? max(meters, 0) : 0
    }
}
