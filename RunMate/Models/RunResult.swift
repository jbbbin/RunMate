import Foundation

/// 끝난 러닝 한 번의 결과. 결과 화면에 보여 주고, 나중에 서버 기록(`RunRecord`)으로 바꿔 저장합니다.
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

    /// 1km를 달리는 데 걸린 평균 시간(초). 거리가 너무 짧으면 `nil`.
    var paceSecondsPerKilometer: Double? {
        guard distanceMeters >= 10, duration > 0 else { return nil }
        return duration / (distanceMeters / 1_000)
    }
}

extension RunResult {
    /// 서버에 저장할 기록으로 바꿉니다. 저장 규칙(`FirestoreService.saveRunRecord`)에 맞지 않는 값이면 `nil`.
    func record(userID: String) -> RunRecord? {
        let seconds = Int(duration.rounded())
        guard distanceMeters > 0, seconds > 0 else { return nil }
        return RunRecord(
            userID: userID,
            distanceMeters: distanceMeters,
            durationSeconds: seconds,
            startedAt: startedAt,
            finishedAt: finishedAt
        )
    }
}
