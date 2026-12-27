import Foundation

/// 워치로 잰 러닝 한 번의 결과입니다. 워치의 "오늘의 기록" 화면과 저장, iPhone으로 보내기에 그대로 씁니다.
struct RunSummary: Codable, Identifiable, Equatable, Sendable {
    /// 러닝 한 번의 번호. 러닝 중에 iPhone과 주고받는 `RunLinkStatus.runID`와 같아서, 함께 달린 러닝을 두 번 기록하지 않습니다.
    let id: String
    var distanceMeters: Double
    /// 일시정지 구간을 뺀 실제 운동 시간(초).
    var durationSeconds: Int
    var startedAt: Date
    /// 종료 시각. 일시정지가 있었다면 `startedAt + durationSeconds`보다 늦습니다.
    var finishedAt: Date
    /// 평균 심박수(bpm). 심박 샘플이 없었으면 nil.
    var averageHeartRate: Double?
    /// 끝냈을 때 참여하고 있던 방들. iPhone에서 방 목록을 받은 적이 없으면 `nil`.
    var roomIDs: [String]?

    /// 기록으로 남길 만한 러닝인지. 거리나 시간이 0이면 남기지 않습니다.
    var isRecordable: Bool { distanceMeters.isFinite && distanceMeters > 0 && durationSeconds > 0 }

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
