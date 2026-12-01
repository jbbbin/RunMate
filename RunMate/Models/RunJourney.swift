import Foundation

/// 러닝 화면이 여정에 대해 알아야 하는 것만 모은 값입니다.
///
/// 지금은 로컬 미리보기 방(`JourneyRoom`)에서 만듭니다. 서버의 방·체크포인트 구조가 정해지면
/// 이 값을 만드는 곳(`init(room:)`)만 바꾸면 되고, 러닝 화면들은 그대로 둘 수 있습니다.
struct RunJourney: Equatable {
    /// 이 러닝이 속한 방. 방 없이 달리면 `nil`.
    var roomID: String?
    /// 지금 달리고 있는 곳. 러닝 화면 제목으로 보여 줍니다.
    var placeName: String
    /// 배경으로 쓸 에셋 이름.
    var backgroundImage: String
    /// 다음 체크포인트 이름. 없으면 도착 화면이 뜨지 않습니다.
    var nextCheckpointName: String?
    /// 이번 러닝을 시작하기 전까지 이 구간에서 이미 달린 거리(m).
    var completedMeters: Double
    /// 다음 체크포인트까지 구간 전체 거리(m).
    var targetMeters: Double

    /// 이번 러닝에서 `runMeters`만큼 달렸을 때의 구간 진행률(0…1).
    func progress(afterRunning runMeters: Double) -> Double {
        guard targetMeters > 0 else { return 0 }
        return min(max((completedMeters + runMeters) / targetMeters, 0), 1)
    }

    /// 이번 러닝에서 `runMeters`만큼 달리면 다음 체크포인트에 닿는지.
    func reachesCheckpoint(afterRunning runMeters: Double) -> Bool {
        // 시작할 때 이미 구간을 다 채운 상태였다면 다시 축하하지 않습니다.
        guard nextCheckpointName != nil, targetMeters > 0, completedMeters < targetMeters else { return false }
        return completedMeters + runMeters >= targetMeters
    }
}

extension RunJourney {
    init(room: JourneyRoom) {
        self.init(
            roomID: room.id,
            placeName: room.location.name,
            backgroundImage: room.location.runningImage,
            nextCheckpointName: room.nextCheckpointName,
            completedMeters: room.completedDistanceMeters,
            targetMeters: room.targetDistanceMeters
        )
    }

    /// 핀한 방이 없을 때(워치에서 먼저 시작한 경우 등) 쓰는 기본 여정.
    static let unpinned = RunJourney(
        roomID: nil,
        placeName: JourneyLocation.seoul.name,
        backgroundImage: JourneyLocation.seoul.runningImage,
        nextCheckpointName: nil,
        completedMeters: 0,
        targetMeters: 0
    )
}
