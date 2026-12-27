import SwiftUI
import UIKit

/// 애플 기본 선택 막대로 기간을 고릅니다. iOS 26부터는 끌면 유리 물방울이 손가락을 따라옵니다.
///
/// SwiftUI의 `Picker`는 막대 색을 앱 전체에 한 번만 정할 수 있어서, 화면마다 색이 다르도록 UIKit 막대를 직접 씁니다.
struct PeriodSegmentedControl: UIViewRepresentable {
    struct Style {
        let selectedColor: UIColor
        let selectedTextColor: UIColor
        let fontName: String
        let fontSize: CGFloat
    }

    let label: String
    let periods: [RunPeriod]
    @Binding var selection: RunPeriod
    let style: Style

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UISegmentedControl {
        let control = UISegmentedControl(items: periods.map(\.rawValue))
        let font = UIFont(name: style.fontName, size: style.fontSize) ?? .systemFont(ofSize: style.fontSize)
        control.selectedSegmentTintColor = style.selectedColor
        control.setTitleTextAttributes([.font: font, .foregroundColor: UIColor.white], for: .normal)
        control.setTitleTextAttributes([.font: font, .foregroundColor: style.selectedTextColor], for: .selected)
        control.accessibilityLabel = label
        control.setContentHuggingPriority(.defaultLow, for: .horizontal)
        control.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        control.addTarget(context.coordinator, action: #selector(Coordinator.didSelect), for: .valueChanged)
        return control
    }

    func updateUIView(_ control: UISegmentedControl, context: Context) {
        context.coordinator.parent = self
        let index = periods.firstIndex(of: selection) ?? UISegmentedControl.noSegment
        if control.selectedSegmentIndex != index { control.selectedSegmentIndex = index }
    }

    @MainActor
    final class Coordinator: NSObject {
        var parent: PeriodSegmentedControl

        init(_ parent: PeriodSegmentedControl) { self.parent = parent }

        @objc func didSelect(_ control: UISegmentedControl) {
            guard parent.periods.indices.contains(control.selectedSegmentIndex) else { return }
            parent.selection = parent.periods[control.selectedSegmentIndex]
        }
    }
}
