import Foundation

/// 친구를 방에 부르는 숫자 6자리.
enum InviteCode {
    static let length = 6

    static func random() -> String { String(format: "%06d", Int.random(in: 0...999_999)) }

    /// 붙여넣은 글에서 숫자만 남깁니다. 예: "123 456" → "123456"
    static func normalize(_ text: String) -> String {
        String(text.filter { $0.isASCII && $0.isNumber }.prefix(length))
    }

    static func isValid(_ code: String) -> Bool { code.count == length && normalize(code) == code }
}
