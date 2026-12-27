import Foundation

/// 여정에서 지나는 도시 12곳. 순서대로 달리며, 누적 거리가 `cumulativeMeters`에 닿으면 도착한 것으로 봅니다.
///
/// 거리 기준은 여기 한 곳에서만 관리합니다. (Figma "Hi-Fi_개발용" 아래 "마일스톤 12개 거리 설정" 표)
/// 서울은 출발점(0km)이고, 마지막 도시인 남극에서 `finishMeters`(600km)까지 달리면 완주입니다.
enum JourneyLocation: String, Codable, CaseIterable, Identifiable {
    case seoul
    case suwon
    case jeonju
    case busan
    case jeju
    case sahara
    case machuPicchu
    case pamukkale
    case pinkSandBeach
    case uyuni
    case iceland
    case antarctica

    /// 여정 전체 거리(m). 여기까지 달리면 완주입니다.
    static let finishMeters: Double = 600_000
    /// 마지막 도시 다음에 오는 목적지의 이름.
    static let finishName = "완주"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .seoul: "서울"
        case .suwon: "수원"
        case .jeonju: "전주"
        case .busan: "부산"
        case .jeju: "제주"
        case .sahara: "사하라 사막"
        case .machuPicchu: "마추픽추"
        case .pamukkale: "파묵칼레"
        case .pinkSandBeach: "핑크샌드비치"
        case .uyuni: "우유니 사막"
        case .iceland: "아이슬란드"
        case .antarctica: "남극"
        }
    }

    /// 출발점부터 이 도시에 도착할 때까지의 누적 거리(m).
    var cumulativeMeters: Double {
        switch self {
        case .seoul: 0
        case .suwon: 10_000
        case .jeonju: 25_000
        case .busan: 50_000
        case .jeju: 80_000
        case .sahara: 120_000
        case .machuPicchu: 170_000
        case .pamukkale: 225_000
        case .pinkSandBeach: 285_000
        case .uyuni: 350_000
        case .iceland: 425_000
        case .antarctica: 505_000
        }
    }

    var next: JourneyLocation? {
        let all = Self.allCases
        guard let index = all.firstIndex(of: self), index + 1 < all.count else { return nil }
        return all[index + 1]
    }
}

/// 누적 거리를 여정 위의 위치로 바꾼 값.
struct JourneyPosition: Equatable {
    /// 가장 최근에 도착한 도시.
    let current: JourneyLocation
    /// 다음 목적지 이름. 마지막 도시에서는 "완주"입니다.
    let nextName: String
    /// 이번 구간의 전체 거리와 그중 달린 거리(m).
    let segmentMeters: Double
    let completedMeters: Double
    /// 600km를 다 달렸는지.
    let isFinished: Bool

    init(totalMeters: Double) {
        let total = totalMeters.isFinite ? max(totalMeters, 0) : 0
        let current = JourneyLocation.allCases.last { $0.cumulativeMeters <= total } ?? .seoul
        let end = current.next?.cumulativeMeters ?? JourneyLocation.finishMeters
        self.current = current
        nextName = current.next?.name ?? JourneyLocation.finishName
        segmentMeters = end - current.cumulativeMeters
        completedMeters = min(total, end) - current.cumulativeMeters
        isFinished = total >= JourneyLocation.finishMeters
    }
}
