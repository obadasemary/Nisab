import WidgetKit

extension WidgetFamily {
    var maximumProviderCount: Int {
        switch self {
        case .systemLarge, .systemExtraLarge: 6
        case .systemMedium, .accessoryCircular, .accessoryRectangular: 3
        default: 1
        }
    }

    func providerCount(for selection: [String]) -> Int {
        selection.isEmpty && isAccessory ? 1 : maximumProviderCount
    }

    var isAccessory: Bool { self == .accessoryCircular || self == .accessoryRectangular }

    var showsDetails: Bool { self == .systemExtraLarge }
}
