import Foundation

/// 러닝 화면에 숫자를 보여 주는 형식을 한곳에 모았습니다.
enum RunFormat {
    /// 달린 거리. 소수 둘째 자리까지, 올림 없이 보여 줍니다. 예: `7.25`
    static func kilometers(_ meters: Double) -> String {
        let hundredths = (max(meters, 0) / 10).rounded(.down)
        return String(format: "%.2f", hundredths / 100)
    }

    /// 달리는 중의 시계. 1시간 전에는 `분:초:1/100초`(예: `42:03:11`), 그 뒤로는 `시:분:초`(예: `1:02:03`).
    static func stopwatch(_ seconds: TimeInterval) -> String {
        let total = max(seconds, 0)
        let whole = Int(total)
        if whole >= 3_600 {
            return String(format: "%d:%02d:%02d", whole / 3_600, whole % 3_600 / 60, whole % 60)
        }
        let hundredths = Int((total - Double(whole)) * 100)
        return String(format: "%02d:%02d:%02d", whole / 60, whole % 60, min(hundredths, 99))
    }

    /// 결과 화면의 러닝 시간. 항상 `시:분:초`. 예: `00:42:03`
    static func duration(_ seconds: TimeInterval) -> String {
        let whole = Int(max(seconds, 0).rounded())
        return String(format: "%02d:%02d:%02d", whole / 3_600, whole % 3_600 / 60, whole % 60)
    }

    /// 1km당 평균 시간. 예: `07’59”/km`. 거리가 너무 짧아 계산할 수 없으면 `--’--”/km`.
    static func pace(_ secondsPerKilometer: Double?) -> String {
        guard let secondsPerKilometer, secondsPerKilometer.isFinite, secondsPerKilometer < 6_000 else {
            return "--’--”/km"
        }
        let whole = Int(secondsPerKilometer.rounded())
        return String(format: "%02d’%02d”/km", whole / 60, whole % 60)
    }

    /// VoiceOver가 읽을 시간. 예: `42분 3초`
    static func spokenDuration(_ seconds: TimeInterval) -> String {
        let whole = Int(max(seconds, 0))
        let hours = whole / 3_600, minutes = whole % 3_600 / 60, rest = whole % 60
        var parts: [String] = []
        if hours > 0 { parts.append("\(hours)시간") }
        if minutes > 0 { parts.append("\(minutes)분") }
        if rest > 0 || parts.isEmpty { parts.append("\(rest)초") }
        return parts.joined(separator: " ")
    }
}

extension String {
    /// 이 낱말 뒤에 붙일 목적격 조사. 받침이 있으면 "을", 없으면 "를". 예: "수원" → "을", "사하라" → "를"
    var objectParticle: String {
        guard let last = unicodeScalars.last, (0xAC00...0xD7A3).contains(last.value) else { return "을(를)" }
        return (last.value - 0xAC00) % 28 == 0 ? "를" : "을"
    }
}
