import Foundation

/// 화면에 찍는 숫자 문자열을 디자인 표기 그대로 만들어 줍니다. 단위("km", "bpm")는 UI가 따로 그립니다.
enum RunFormat {
    /// 값이 없을 때의 페이스 표기.
    static let undefinedPace = "--’--”"
    /// 값이 없을 때의 심박 표기.
    static let undefinedHeartRate = "--"

    /// 거리(m) → km 소수 둘째 자리. 예: 5280 → "5.28"
    /// 아직 달리지 않은 거리가 보이지 않도록 반올림이 아니라 버림입니다(29,999m → "29.99").
    static func kilometers(fromMeters meters: Double) -> String {
        guard meters.isFinite, meters > 0 else { return "0.00" }
        let hundredths = (meters / 10 + 1e-6).rounded(.down) // 10m 단위
        return String(format: "%.2f", hundredths / 100)
    }

    /// 러닝 중 시계. 예: "42:34", 1시간 이후에는 "1:02:34"
    static func runningClock(_ elapsed: TimeInterval) -> String {
        let (hours, minutes, seconds) = components(elapsed)
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    /// 요약 화면의 시간. 예: "00:42:18"
    static func summaryDuration(seconds: Int) -> String {
        let (hours, minutes, seconds) = components(TimeInterval(seconds))
        return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
    }

    /// 페이스(초/km). 예: 479 → "07’59”". nil이거나 표기할 수 없는 값(100분/km 이상)이면 "--’--”"
    static func pace(secondsPerKilometer: Double?) -> String {
        guard let pace = secondsPerKilometer, pace.isFinite, pace > 0 else { return undefinedPace }
        let total = Int(pace.rounded())
        guard total < 100 * 60 else { return undefinedPace }
        return String(format: "%02d’%02d”", total / 60, total % 60)
    }

    /// 심박수(bpm) 정수. 아직 샘플이 없으면 "--"
    static func heartRate(_ bpm: Double?) -> String {
        guard let bpm, bpm.isFinite, bpm > 0 else { return undefinedHeartRate }
        return String(Int(bpm.rounded()))
    }

    private static func components(_ interval: TimeInterval) -> (hours: Int, minutes: Int, seconds: Int) {
        let total = interval.isFinite ? Int(max(interval, 0)) : 0
        return (total / 3_600, (total % 3_600) / 60, total % 60)
    }
}
