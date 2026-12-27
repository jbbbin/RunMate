import SwiftUI
import UIKit

enum MainTab: String, CaseIterable {
    case running
    case rooms

    var title: LocalizedStringKey {
        switch self {
        case .running: "러닝"
        case .rooms: "방 목록"
        }
    }

    var symbol: String {
        switch self {
        case .running: "figure.run"
        case .rooms: "person.3.fill"
        }
    }
}

extension EnvironmentValues {
    /// 하단 탭이 안전 영역 위로 차지하는 높이. 탭은 화면 위에 떠 있어서, 아래쪽에 버튼을 두는 화면은 이만큼 띄워야 합니다.
    @Entry var mainTabBarHeight: CGFloat = 0
}

extension View {
    /// 스크롤 화면을 끝까지 내렸을 때 마지막 내용이 하단 탭 위로 올라오게 합니다.
    func scrollsClearOfMainTabBar() -> some View {
        modifier(MainTabBarScrollMargin())
    }
}

private struct MainTabBarScrollMargin: ViewModifier {
    @Environment(\.mainTabBarHeight) private var tabBarHeight

    func body(content: Content) -> some View {
        content.contentMargins(.bottom, tabBarHeight, for: .scrollContent)
    }
}

struct MainTabBar: View {
    @Binding var selection: MainTab
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selectionAnimation
    @ScaledMetric(relativeTo: .caption2) private var width: CGFloat = 190
    @ScaledMetric(relativeTo: .body) private var symbolSize: CGFloat = 24

    var body: some View {
        HStack(spacing: 0) {
            ForEach(MainTab.allCases, id: \.self) { tab in
                tabButton(tab)
            }
        }
        .padding(4)
        .frame(maxWidth: min(width, 312))
        .modifier(TabBarGlass())
        // 아이콘이 검은색이라, 어두운 화면에서도 유리는 밝게 둡니다.
        .environment(\.colorScheme, .light)
        .padding(.horizontal, 16)
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("하단 탭")
    }

    private func tabButton(_ tab: MainTab) -> some View {
        let isSelected = selection == tab

        return Button {
            selection = tab
        } label: {
            VStack(spacing: 2) {
                Image(systemName: tab.symbol)
                    .font(.system(size: symbolSize, weight: isSelected ? .bold : .medium))
                    .accessibilityHidden(true)
                Text(tab.title)
                    .font(.caption2.weight(isSelected ? .bold : .medium))
                    .lineLimit(1)
            }
            // 회색은 유리 뒤의 배경색에 묻혀 사라지므로 두 탭 모두 검은색으로 쓰고, 선택은 굵기와 바탕으로 구분합니다.
            .foregroundStyle(.black)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background {
                if isSelected {
                    Capsule()
                        .fill(.black.opacity(0.12))
                        .matchedGeometryEffect(id: "selection", in: selectionAnimation)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("mainTab.\(tab.rawValue)")
    }
}

private struct TabBarGlass: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular.interactive(), in: .capsule)
        } else {
            content.background(.regularMaterial, in: .capsule)
        }
    }
}
