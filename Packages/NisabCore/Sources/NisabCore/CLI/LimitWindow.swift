import Foundation

public struct LimitWindow: Sendable, Equatable {
    public let label: String
    public let window: RateWindow
    public let pace: Pace?
}

extension ProviderUsage {
    private static let quotaSummaryPrefix = "antigravity-quota-summary-"

    var mainWindowsRepeatExtras: Bool {
        extraRateWindows.contains { $0.id.hasPrefix(Self.quotaSummaryPrefix) }
    }

    public var limitWindows: [LimitWindow] {
        (mainWindowsRepeatExtras ? [] : mainWindows) + extraWindows
    }

    var headlineWindows: [LimitWindow] {
        mainWindowsRepeatExtras ? Array(extraWindows.prefix(2)) : mainWindows
    }

    private var mainWindows: [LimitWindow] {
        [
            primary.map { LimitWindow(label: primaryLabel, window: $0, pace: primaryPace) },
            secondary.map { LimitWindow(label: secondaryLabel, window: $0, pace: secondaryPace) },
        ].compactMap(\.self)
    }

    private var extraWindows: [LimitWindow] {
        extraRateWindows.map { LimitWindow(label: $0.title, window: $0.window, pace: nil) }
    }
}
