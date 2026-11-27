import Foundation

/// 한 번의 러닝 결과입니다. "오늘의 기록" 화면과 로컬 저장, 추후 iOS 동기화에 그대로 씁니다.
/// iOS `RunRecord`(users/{uid}/runRecords)와 필드·단위(m, 초)를 맞췄고, `userID`는 iOS 쪽에서 채웁니다.
struct RunSummary: Codable, Identifiable, Equatable, Sendable {
    /// 워치에서 만든 고유 ID. 동기화 시 중복 업로드를 막는 키로 쓸 수 있습니다.
    let id: String
    var distanceMeters: Double
    /// 일시정지 구간을 뺀 실제 운동 시간(초).
    var durationSeconds: Int
    var startedAt: Date
    /// 종료 시각. 일시정지가 있었다면 `startedAt + durationSeconds`보다 늦습니다.
    var finishedAt: Date
    /// 평균 심박수(bpm). 심박 샘플이 없었으면 nil.
    var averageHeartRate: Double?

    init(
        id: String = UUID().uuidString,
        distanceMeters: Double,
        durationSeconds: Int,
        startedAt: Date,
        finishedAt: Date,
        averageHeartRate: Double? = nil
    ) {
        self.id = id
        self.distanceMeters = distanceMeters
        self.durationSeconds = durationSeconds
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.averageHeartRate = averageHeartRate
    }

    /// 평균 페이스(초/km). iOS `RunRecord`와 같은 식이며, 거리나 시간이 0이면 nil.
    var averagePaceSecondsPerKilometer: Double? {
        guard distanceMeters > 0, durationSeconds > 0 else { return nil }
        return Double(durationSeconds) / (distanceMeters / 1_000)
    }
}
