import WidgetKit

extension WidgetFamily {
    var maximumProviderCount: Int {
        switch self {
        case .systemLarge, .systemExtraLarge: 6
        case .systemMedium: 3
        default: 1
        }
    }

    var showsDetails: Bool { self == .systemExtraLarge }
}
