import Foundation

public struct PaceText: Sendable, Equatable {
    public let headline: String
    public let detail: String?
    public let tone: Tone

    public enum Tone: Sendable, Equatable {
        case reserve, deficit, neutral
    }

    public init(headline: String, detail: String?, tone: Tone) {
        self.headline = headline
        self.detail = detail
        self.tone = tone
    }
}

public enum PaceTextBuilder {
    public static func text(for pace: Pace?, now: Date, locale: Locale = DisplayLocale.current) -> PaceText? {
        guard let pace else { return nil }
        let percent = DisplayText.percent(String(abs(pace.deltaPercent)), locale: locale)
        if pace.deltaPercent > 0 {
            let headline = String(localized: LocalizedStringResource(
                "pace.deficit", defaultValue: "\(percent) in deficit", locale: locale, bundle: .core, comment: "Using faster than the limit allows"
            ))
            let detail = pace.etaSeconds.map { seconds in
                let duration = DisplayDuration.text(seconds: seconds, locale: locale)
                return String(localized: LocalizedStringResource("runs out in \(duration)", locale: locale, bundle: .core, comment: "Time until the limit is used up, such as 2d 3h"))
            }
            return PaceText(headline: headline, detail: detail, tone: .deficit)
        }
        if pace.deltaPercent < 0 {
            let headline = String(localized: LocalizedStringResource(
                "pace.reserve", defaultValue: "\(percent) in reserve", locale: locale, bundle: .core, comment: "Using slower than the limit allows"
            ))
            let detail = String(localized: LocalizedStringResource("lasts until reset", locale: locale, bundle: .core, comment: "The limit is enough until it resets"))
            return PaceText(headline: headline, detail: detail, tone: .reserve)
        }
        let headline = String(localized: LocalizedStringResource("on pace", locale: locale, bundle: .core, comment: "Usage matches the time passed in the window"))
        return PaceText(headline: headline, detail: nil, tone: .neutral)
    }
}
