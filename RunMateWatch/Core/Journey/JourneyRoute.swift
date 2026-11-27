import Foundation

/// 여정 위의 한 지점입니다. 누적 거리가 `cumulativeMeters`를 넘으면 도착한 것으로 봅니다.
struct JourneyCheckpoint: Identifiable, Hashable, Sendable {
    /// iOS `JourneyLocation.rawValue`와 같은 표기를 씁니다 (seoul, suwon, …).
    let id: String
    /// 전체 이름. 예: "수원화성"
    let name: String
    /// 도착 타이틀에 쓰는 짧은 이름. 예: "수원"
    let arrivalName: String
    /// 서울 출발점부터의 누적 거리(m).
    let cumulativeMeters: Double
    /// 러닝 배경 이미지 에셋 이름.
    let backgroundAssetName: String

    /// 도착 축하 화면 타이틀. 예: "수원 도착!"
    var arrivalTitle: String { "\(arrivalName) 도착!" }

    fileprivate init(_ id: String, _ name: String, arrival: String, km: Double, asset: String) {
        self.id = id
        self.name = name
        self.arrivalName = arrival
        self.cumulativeMeters = km * 1_000
        self.backgroundAssetName = asset
    }
}

/// 누적 거리를 여정 위의 위치로 환산한 결과입니다.
struct JourneyPosition: Equatable, Sendable {
    /// 계산에 쓴 누적 거리(m). 음수·NaN은 0으로 보정됩니다.
    let totalMeters: Double
    /// 가장 최근에 도착한 체크포인트. 배경은 `current.backgroundAssetName`을 씁니다.
    let current: JourneyCheckpoint
    /// 다음 목적지. 마지막 체크포인트에 도착했으면 nil.
    let next: JourneyCheckpoint?
    /// 현재 구간(current → next) 진행률 0…1. 여정이 끝났으면 1.
    let segmentProgress: Double
    /// 다음 체크포인트까지 남은 거리(m). 여정이 끝났으면 0.
    let remainingMeters: Double
}

/// 여정 경로와, 거리 → 위치 계산을 담당하는 순수 함수 모음입니다.
enum JourneyRoute {
    /// 체크포인트 표. 누적 거리(km)는 여기 한 곳에서만 관리합니다.
    /// 반드시 누적 거리 오름차순이어야 하고 첫 항목은 0km(출발점)여야 합니다.
    static let checkpoints: [JourneyCheckpoint] = [
        .init("seoul",         "서울",         arrival: "서울",         km: 0,     asset: "JourneySeoul"),
        .init("suwon",         "수원화성",      arrival: "수원",         km: 30,    asset: "JourneySuwon"),
        .init("jeonju",        "전주 한옥마을",  arrival: "전주",         km: 190,   asset: "JourneyJeonju"),
        .init("busan",         "부산 광안대교",  arrival: "부산",         km: 380,   asset: "JourneyBusan"),
        .init("jeju",          "제주",         arrival: "제주",         km: 680,   asset: "JourneyJeju"),
        .init("sahara",        "사하라 사막",   arrival: "사하라 사막",   km: 1_480, asset: "JourneySahara"),
        .init("machuPicchu",   "마추픽추",      arrival: "마추픽추",      km: 2_780, asset: "JourneyMachuPicchu"),
        // ⚠️ 아래 5곳은 디자인 미확정(임시값: 직전 +1,300km). 확정되면 km 숫자만 바꾸면 됩니다.
        .init("pamukkale",     "파묵칼레",      arrival: "파묵칼레",      km: 4_080, asset: "JourneyPamukkale"),     // 임시
        .init("pinkSandBeach", "핑크샌드비치",   arrival: "핑크샌드비치",   km: 5_380, asset: "JourneyPinkSandBeach"), // 임시
        .init("uyuni",         "우유니 사막",   arrival: "우유니 사막",   km: 6_680, asset: "JourneyUyuni"),         // 임시
        .init("iceland",       "아이슬란드",    arrival: "아이슬란드",    km: 7_980, asset: "JourneyIceland"),       // 임시
        .init("antarctica",    "남극 기지",     arrival: "남극 기지",     km: 9_280, asset: "JourneyAntarctica"),    // 임시
    ]

    /// 출발점(서울).
    static var start: JourneyCheckpoint { checkpoints[0] }

    /// 누적 거리에서 가장 최근에 도착한 체크포인트의 인덱스. 경계값은 도착으로 칩니다(30,000m → 수원).
    static func currentIndex(atTotalMeters meters: Double) -> Int {
        let total = sanitized(meters)
        return checkpoints.lastIndex { $0.cumulativeMeters <= total } ?? 0
    }

    /// 누적 거리 → 현재/다음 체크포인트, 구간 진행률, 남은 거리.
    static func position(atTotalMeters meters: Double) -> JourneyPosition {
        let total = sanitized(meters)
        let index = currentIndex(atTotalMeters: total)
        let current = checkpoints[index]
        guard index + 1 < checkpoints.count else {
            return JourneyPosition(totalMeters: total, current: current, next: nil, segmentProgress: 1, remainingMeters: 0)
        }
        let next = checkpoints[index + 1]
        let segment = next.cumulativeMeters - current.cumulativeMeters
        let progress = segment > 0 ? (total - current.cumulativeMeters) / segment : 1
        return JourneyPosition(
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
