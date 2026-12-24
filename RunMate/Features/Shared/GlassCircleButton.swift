import SwiftUI

/// 동그란 유리 버튼의 아이콘. 상단 바와 홈의 버튼이 같은 모양이 되도록 함께 씁니다.
///
/// iOS 26부터는 시스템이 상단 바 버튼에 유리를 직접 입힙니다. 여기서 배경이나 버튼 스타일을 더하면
/// 버튼 두 개가 겹쳐 보이므로, 상단 바에서는 아이콘만 그립니다.
struct GlassCircleIcon: View {
    enum Placement {
        case toolbar
        /// 상단 바가 아닌 화면 안. 유리를 직접 입힙니다.
        case content
    }

    let systemName: String
    var placement = Placement.toolbar

    private static let size: CGFloat = 44

    var body: some View {
        let icon = Image(systemName: systemName)
            .font(.system(size: 19, weight: placement == .content ? .bold : .semibold))

        if #available(iOS 26.0, *) {
            switch placement {
            case .toolbar:
                // 시스템이 아이콘 폭에 여백을 더해 유리를 그리므로, 넓은 아이콘도 원이 되도록 폭을 맞춥니다.
                icon.frame(width: 18, height: 18)
            case .content:
                icon
                    .frame(width: Self.size, height: Self.size)
                    .contentShape(Circle())
                    .glassEffect(.regular.interactive(), in: .circle)
            }
        } else {
            icon
                .frame(width: Self.size, height: Self.size)
                .background(.ultraThinMaterial, in: Circle())
                .overlay { Circle().strokeBorder(.white.opacity(0.3), lineWidth: 1) }
                .contentShape(Circle())
        }
    }
}

/// 상단 바의 뒤로 버튼. 시스템 뒤로 버튼을 숨긴 화면에서 씁니다.
struct ToolbarBackButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) { GlassCircleIcon(systemName: "chevron.left") }
            .accessibilityLabel("뒤로")
    }
}
