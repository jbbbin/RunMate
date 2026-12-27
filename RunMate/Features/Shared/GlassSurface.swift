import SwiftUI

extension View {
    /// 애플 유리를 입힙니다. 유리가 없는 iOS 25까지는 `fallback`을 뒤에 그립니다.
    ///
    /// `isInteractive`를 켜면 누를 때 유리가 스스로 반응합니다. 눌러도 아무 일이 없는 상태에서는 꺼 둡니다.
    @ViewBuilder
    func glassSurface<S: Shape, Fallback: View>(
        in shape: S,
        tint: Color? = nil,
        isInteractive: Bool = true,
        @ViewBuilder fallback: () -> Fallback
    ) -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular.tint(tint).interactive(isInteractive), in: shape)
        } else {
            background { fallback() }
        }
    }
}
