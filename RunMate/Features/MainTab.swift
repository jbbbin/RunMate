import SwiftUI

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
