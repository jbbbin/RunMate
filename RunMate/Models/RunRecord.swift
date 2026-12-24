import Foundation

/// 러닝 한 번의 기록. 누가, 어느 방들에서, 얼마나 달렸는지를 담습니다.
///
/// Firestore: `users/{uid}/runRecords/{recordID}`, 같은 내용을 `rooms/{roomID}/records/{recordID}`에도 둡니다.
struct RunRecord: Codable, Identifiable {
    /// 러닝 한 번의 번호이자 서버 문서 ID.
    var id: String?
    var userID: String
    var distanceMeters: Double
    var durationSeconds: Int
    var startedAt: Date
    var finishedAt: Date
    /// 이 거리를 더한 방들. 끝낸 순간에 참여하고 있던 모든 방입니다.
    var roomIDs: [String] = []
    /// 분당 평균 심박수. 워치로 쟀을 때만 있습니다. 건강 정보라서 서버에는 올리지 않고 이 기기에만 둡니다.
    var averageHeartRate: Double?
    /// 1분마다 달린 거리(m).
    var minuteMeters: [Double]?

    var averagePaceSecondsPerKilometer: Double? {
        guard distanceMeters > 0, durationSeconds > 0 else { return nil }
        return Double(durationSeconds) / (distanceMeters / 1_000)
    }
}
