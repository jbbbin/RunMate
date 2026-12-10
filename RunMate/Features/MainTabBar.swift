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
        .background { glassBackground }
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
                    .font(.system(size: symbolSize, weight: .medium))
                    .accessibilityHidden(true)
                Text(tab.title)
                    .font(.caption2.weight(.medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Color.black : Color(uiColor: .systemGray))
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

    @ViewBuilder
    private var glassBackground: some View {
        if #available(iOS 26.0, *) {
            Color.clear.glassEffect(.regular, in: .capsule)
        } else {
            Capsule().fill(.regularMaterial)
        }
    }
}
