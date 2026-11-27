import Foundation

/// VoiceOver가 기록 값을 자연스러운 한국어로 읽도록 만드는 문장들입니다.
/// 화면 표기("5.28", "00:42:18", "07’59”")는 `RunFormat`이, 읽는 문장은 여기서 같은 규칙(버림·반올림)으로 만듭니다.
enum RunSpeech {
    /// 예: 5280 → "5.28 킬로미터"
    static func distance(meters: Double) -> String {
        "\(RunFormat.kilometers(fromMeters: meters)) 킬로미터"
    }

    /// 예: 2538 → "42분 18초", 3725 → "1시간 2분 5초", 0 → "0초"
    static func duration(seconds: Int) -> String {
        let total = max(seconds, 0)
        let parts = [
            (total / 3_600, "시간"),
            ((total % 3_600) / 60, "분"),
            (total % 60, "초"),
        ]
        .filter { $0.0 > 0 }
        .map { "\($0.0)\($0.1)" }
        return parts.isEmpty ? "0초" : parts.joined(separator: " ")
    }

    /// 예: 479 → "1킬로미터당 7분 59초". 값이 없거나 표기할 수 없으면 "기록 없음"
    static func pace(secondsPerKilometer: Double?) -> String {
        guard RunFormat.pace(secondsPerKilometer: secondsPerKilometer) != RunFormat.undefinedPace,
              let pace = secondsPerKilometer
        else { return "기록 없음" }
        return "1킬로미터당 \(duration(seconds: Int(pace.rounded())))"
    }

    /// 예: 148 → "분당 148회". 아직 측정 전이면 "측정 중"
    static func heartRate(_ bpm: Double?) -> String {
        let text = RunFormat.heartRate(bpm)
        return text == RunFormat.undefinedHeartRate ? "측정 중" : "분당 \(text)회"
    }
}
