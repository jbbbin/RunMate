import Foundation

/// 러닝 화면이 여정에 대해 알아야 하는 것만 모은 값입니다.
///
/// 핀한 방(`JourneyRoom`)에서 만듭니다. 러닝 화면들은 방을 직접 보지 않고 이 값만 봅니다.
/// 여정 전체의 누적 거리를 들고 있어서, 한 번에 체크포인트를 여러 곳 지나도 다음 구간으로 이어집니다.
struct RunJourney: Codable, Equatable {
    /// 이 러닝이 속한 방. 방 없이 달리면 `nil`.
    var roomID: String?
    /// 이번 러닝을 시작하기 전까지 방에 쌓인 거리(m). 방 없이 달리면 `nil`이고, 이때는 도착 화면이 뜨지 않습니다.
    var startMeters: Double?

    /// 이번 러닝에서 `runMeters`만큼 달렸을 때 있는 도시.
    func place(afterRunning runMeters: Double) -> JourneyLocation {
        position(afterRunning: runMeters)?.current ?? .seoul
    }

    /// 이번 러닝에서 `runMeters`만큼 달렸을 때의 구간 진행률(0…1). 도시에 도착하면 다시 0부터 찹니다.
    func progress(afterRunning runMeters: Double) -> Double {
        guard let position = position(afterRunning: runMeters), position.segmentMeters > 0 else { return 0 }
        return min(max(position.completedMeters / position.segmentMeters, 0), 1)
    }

    /// 이번 러닝에서 `from`m를 넘어 `to`m까지 달리는 동안 도착한 곳들. 지난 순서대로입니다.
    func checkpoints(from: Double, to: Double) -> [String] {
        guard let startMeters else { return [] }
        let stops = JourneyLocation.allCases.map { ($0.name, $0.cumulativeMeters) }
            + [(JourneyLocation.finishName, JourneyLocation.finishMeters)]
        return stops.filter { startMeters + from < $0.1 && $0.1 <= startMeters + to }.map(\.0)
    }

    private func position(afterRunning runMeters: Double) -> JourneyPosition? {
        startMeters.map { JourneyPosition(totalMeters: $0 + runMeters) }
    }
}

extension RunJourney {
    init(room: JourneyRoom) {
        self.init(roomID: room.id, startMeters: room.totalDistanceMeters)
    }

    /// 핀한 방이 없을 때(워치에서 먼저 시작한 경우 등) 쓰는 기본 여정.
    static let unpinned = RunJourney(roomID: nil, startMeters: nil)
}
