import Foundation

/// 끝난 러닝 한 번의 결과. 결과 화면에 보여 주고, `RunRecordStore`가 기록으로 저장합니다.
struct RunResult: Equatable {
    /// 누가 쟀는지. 워치가 쟀다면 워치 쪽에도 같은 운동 기록이 남아 있습니다.
    enum Source: String, Equatable {
        case phone
        case watch
    }

    var distanceMeters: Double
    /// 일시정지한 시간을 뺀 러닝 시간(초).
    var duration: TimeInterval
    var startedAt: Date
    var finishedAt: Date
    /// 이번 러닝 중에 지난 체크포인트. 없으면 `nil`.
    var passedCheckpointName: String?
    var source: Source
    /// 분당 평균 심박수. 워치가 쟀을 때만 있습니다.
    var averageHeartRate: Double?
    /// 워치가 잰 러닝의 번호. iPhone이 쟀다면 `nil`.
    var watchRunID: UUID?
    /// 워치의 최종 값을 받지 못한 채 끝났는지. 워치가 나중에 보내 주면 그 값으로 고칩니다.
    var awaitsWatch = false

    /// 1km를 달리는 데 걸린 평균 시간(초). 거리가 너무 짧으면 `nil`.
    var paceSecondsPerKilometer: Double? {
        guard distanceMeters >= 10, duration > 0 else { return nil }
        return duration / (distanceMeters / 1_000)
    }
}
