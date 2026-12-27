import Foundation

/// 닉네임과 방 이름에 쓸 수 없는 말을 거릅니다.
///
/// 저장하기 전에 막고, 다른 사람이 보낸 이름도 화면에 보여 주기 전에 한 번 더 확인합니다.
/// 모든 표현을 막을 수는 없으므로 신고와 차단을 함께 둡니다.
enum NameFilter {
    /// 이름 어디에 들어 있어도 막는 말.
    private static let blocked = [
        "시발", "씨발", "씨팔", "씨바", "ㅅㅂ", "ㅆㅂ", "병신", "븅신", "ㅂㅅ", "지랄", "ㅈㄹ", "좆", "존나", "썅", "쌍년", "쌍놈",
        "개새끼", "개색기", "개세끼", "이새끼", "미친놈", "미친년", "창녀", "창놈", "섹스", "강간", "느금마", "니애미", "니미럴", "엠창",
        "한남충", "김치녀", "짱깨", "쪽바리", "일베", "야동",
        "fuck", "shit", "bitch", "nigger", "nigga", "faggot", "cunt", "whore", "slut", "pussy", "penis", "vagina", "porn",
        "asshole", "hitler", "nazi"
    ]
    /// 다른 말의 일부로 흔히 쓰여서, 이름 전체가 이 말일 때만 막는 말.
    private static let blockedAlone: Set = ["보지", "자지", "자살", "새끼", "애미", "애비", "sex", "rape", "kill"]
    /// 막는 말이 들어 있지만 괜찮은 말. 예: "다시 발로 뛰자", "건강 간식"
    private static let allowed = ["다시발", "시발점", "건강간", "shita"]

    static func isAllowed(_ name: String) -> Bool {
        // "시 1 발"처럼 사이에 넣은 공백, 숫자, 기호는 빼고 봅니다.
        var letters = normalized(name)
        guard !blockedAlone.contains(letters) else { return false }
        for word in allowed { letters = letters.replacingOccurrences(of: word, with: " ") }
        // 자음만 이어 쓰면 뒤 글자와 한 글자로 묶여 세어지므로 글자가 아닌 코드 단위로 찾습니다.
        return !blocked.contains { letters.range(of: normalized($0), options: .literal) != nil }
    }

    /// 전각 문자나 풀어 쓴 자모를 같은 꼴로 맞추고 글자만 남깁니다.
    private static func normalized(_ text: String) -> String {
        var letters = String.UnicodeScalarView()
        letters.append(contentsOf: text.decomposedStringWithCompatibilityMapping.precomposedStringWithCanonicalMapping
            .lowercased().unicodeScalars
            .filter { CharacterSet.letters.contains($0) })
        return String(letters)
    }
}
