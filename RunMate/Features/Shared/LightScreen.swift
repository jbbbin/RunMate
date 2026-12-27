import SwiftUI

extension EnvironmentValues {
    /// 지금 보이는 밝은 화면들. 비어 있으면 상태 막대(시계, 배터리)가 흰색입니다.
    @Entry var lightScreens: Binding<Set<UUID>> = .constant([])
}

extension View {
    /// 바탕이 밝은 화면에 붙입니다. 이 화면이 보이는 동안에만 상태 막대가 검은색이 됩니다.
    ///
    /// 앱은 대부분 도시 그림이나 어두운 바탕이라 흰색이 기본입니다. 새 도시나 어두운 화면에는 따로 할 일이 없습니다.
    func lightScreen() -> some View {
        modifier(LightScreen())
    }
}

/// 화면이 넘어가는 동안에는 두 화면이 함께 떠 있어, 켜고 끄는 값 하나 대신 화면마다 표시를 남깁니다.
private struct LightScreen: ViewModifier {
    @Environment(\.lightScreens) private var lightScreens
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear { lightScreens.wrappedValue.insert(id) }
            .onDisappear { lightScreens.wrappedValue.remove(id) }
    }
}
