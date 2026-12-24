import Foundation

public struct WidgetContent: Equatable, Sendable {
    public let providers: [ProviderEntry]
    public let generatedAt: Date?
    public let isStale: Bool
    public let hasNoData: Bool

    public init(
        snapshot: UsageSnapshot?, providerIdentifiers: [String] = [], maximumProviderCount: Int = 3, isDetailed: Bool = false,
        now: Date, locale: Locale = DisplayLocale.current
    ) {
        generatedAt = snapshot?.generatedAt
        let isStale = snapshot.map { Freshness.isStale(generatedAt: $0.generatedAt, now: now) } ?? false
        self.isStale = isStale
        hasNoData = snapshot == nil
        guard let snapshot else {
            providers = []
            return
        }
        func entry(_ identifier: String, _ usage: ProviderUsage?) -> ProviderEntry {
            ProviderEntry(identifier: identifier, usage: usage, isDetailed: isDetailed, showsPace: isDetailed && !isStale, now: now, locale: locale)
        }
        var seen: Set<String> = []
        if providerIdentifiers.isEmpty {
            let ordered = snapshot.providers.filter { $0.error == nil } + snapshot.providers.filter { $0.error != nil }
            providers = ordered.filter { seen.insert($0.provider).inserted }
                .prefix(max(0, maximumProviderCount)).map { entry($0.provider, $0) }
        } else {
            providers = providerIdentifiers.filter { seen.insert($0).inserted }.prefix(max(0, maximumProviderCount)).map { identifier in
                entry(identifier, snapshot.providers.first { $0.provider == identifier })
            }
        }
    }

    public enum ProviderError: Equatable, Sendable {
        case failed
        case unavailable

        public func message(locale: Locale = DisplayLocale.current) -> String {
            switch self {
            case .failed: String(localized: LocalizedStringResource("Could not load usage", locale: locale, bundle: .core))
            case .unavailable: String(localized: LocalizedStringResource("Unavailable", locale: locale, bundle: .core, comment: "A provider that is not in the latest reading"))
            }
        }
    }

    public struct ProviderEntry: Equatable, Sendable {
        public let identifier: String
        public let title: String
        public let windows: [WindowEntry]
        public let pace: PaceText?
        public let error: ProviderError?

        init(
            identifier: String, usage: ProviderUsage?, isDetailed: Bool, showsPace: Bool, now: Date,
            locale: Locale = DisplayLocale.current
        ) {
            self.identifier = identifier
            title = identifier.prefix(1).uppercased() + identifier.dropFirst()
            guard let usage else {
                windows = []
                pace = nil
                error = .unavailable
                return
            }
            guard usage.error == nil else {
                windows = []
                pace = nil
                error = .failed
                return
            }
            error = nil
            windows = (isDetailed ? usage.limitWindows : usage.headlineWindows).map {
                WindowEntry(label: $0.label, window: $0.window, now: now, locale: locale)
            }
            pace = showsPace ? Self.pace(for: usage, now: now, locale: locale) : nil
        }

        private static func pace(for usage: ProviderUsage, now: Date, locale: Locale) -> PaceText? {
            let (pace, window) = usage.secondaryPace.map { ($0, usage.secondary) } ?? (usage.primaryPace, usage.primary)
            if let resetsAt = window?.resetsAt, resetsAt <= now { return nil }
            return PaceTextBuilder.text(for: pace, now: now, locale: locale).map {
                PaceText(headline: $0.headline, detail: nil, tone: $0.tone)
            }
        }
    }

    public struct WindowEntry: Equatable, Sendable {
        public let label: String
        public let usedPercent: Double
        public let fraction: Double
        public let resetsAt: Date?
        public let countdown: String?

        init(label: String, window: RateWindow, now: Date, locale: Locale = DisplayLocale.current) {
            self.label = WindowLabel.text(label, locale: locale)
            usedPercent = window.usedPercent.isFinite ? window.usedPercent : 0
            fraction = min(1, max(0, usedPercent / 100))
            resetsAt = window.resetsAt
            countdown = window.resetsAt.map { CountdownFormatter.resets($0, now: now, locale: locale) }
        }
    }
}
