import SwiftUI

extension View {
    /// 입력이 끝났을 때 닉네임을 제한 글자 수로 자릅니다.
    ///
    /// 한글은 조합 중인 글자를 지웠다 다시 넣는 방식으로 입력됩니다. 입력 도중에 글자를 자르면
    /// 다음 자모가 앞 글자를 지워 버리므로, 입력하는 동안에는 넘쳐도 그대로 두고 저장만 막습니다.
    func limitsNickname(_ nickname: Binding<String>, isEditing: Bool) -> some View {
        onChange(of: isEditing) { _, isEditing in
            guard !isEditing, nickname.wrappedValue.count > LocalProfile.nicknameLimit else { return }
            let trimmed = nickname.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
            nickname.wrappedValue = String(trimmed.prefix(LocalProfile.nicknameLimit))
        }
    }
}
