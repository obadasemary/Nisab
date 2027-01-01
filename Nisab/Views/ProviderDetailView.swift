import NisabCore
import SwiftUI

struct ProviderDetailModel {
    struct Header: Equatable {
        let title: String
        let accountEmail: String?
        let plan: String?
        let updated: String?
    }

    struct WindowDetail: Equatable {
        let label: String
        let usedPercent: Double
        let countdown: String?
        let pace: PaceText?

        var row: WindowRow {
            WindowRow(label: label, usedPercent: usedPercent, countdown: countdown)
        }
    }

    let header: Header
    let windows: [WindowDetail]
    let renews: String?
    let credits: [CreditsCardLine]

    init(_ usage: ProviderUsage, credits: ProviderCredits? = nil, now: Date, timeZone: TimeZone = .current) {
        header = Header(
            title: ProviderCardModel.title(for: usage.provider),
            accountEmail: usage.identity?.accountEmail.map { DisplayText.isolated($0) },
            plan: usage.identity?.loginMethod.map { DisplayText.isolated($0) },
            updated: usage.updatedAt.map { Self.updatedText($0, now: now) }
        )
        guard usage.error == nil else {
            windows = []
            renews = nil
            self.credits = []
            return
        }

        windows = usage.limitWindows.map { Self.window($0.label, $0.window, pace: $0.pace, now: now) }

        renews = usage.subscriptionRenewsAt.map {
            let day = DisplayDate.text($0, .monthDayYear, timeZone: timeZone)
            return String(localized: "Plan renews \(day)", locale: DisplayLocale.current, comment: "The day the subscription renews")
        }

        self.credits = CreditsCard.lines(details: usage.details, credits: credits, now: now, timeZone: timeZone)
    }

    private static func window(_ label: String, _ window: RateWindow, pace: Pace?, now: Date) -> WindowDetail {
        WindowDetail(
            label: WindowLabel.text(label),
            usedPercent: window.usedPercent,
            countdown: window.resetsAt.map { CountdownFormatter.resets($0, now: now) },
            pace: PaceTextBuilder.text(for: pace, now: now)
        )
    }

    private static func updatedText(_ date: Date, now: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = DisplayLocale.current
        let relative = formatter.localizedString(for: date, relativeTo: now)
        return String(localized: "Updated \(relative)", locale: DisplayLocale.current, comment: "Followed by how long ago")
    }
}

struct ProviderDetailView: View {
    @Environment(\.themeStyle) private var style
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let usage: ProviderUsage
    let remembered: ProviderReading?
    let cost: ProviderCostDetailModel?
    let pace: [QuotaPaceSeries]
    let credits: ProviderCredits?
    let now: Date
    let staleMessage: String?
    let showsStaleBanner: Bool
    let places: ScrollPlaces
    let isWide: Bool

    var body: some View {
        let model = ProviderDetailModel(usage, credits: credits, now: now)
        let card = ProviderCardModel(usage, remembered: remembered, now: now)
        PlacedScrollView(.details(usage.provider), places: places, isWide: isWide) {
            CardColumnsLayout(stacks: dynamicTypeSize.isAccessibilitySize) {
                if showsStaleBanner, let staleMessage {
                    StaleBanner(message: staleMessage)
                }
                VStack(alignment: .leading, spacing: 16) {
                    DetailHeaderSection(header: model.header).scrollSection("header")
                    if let failure = card.failure {
                        VStack(alignment: .leading, spacing: 14) {
                            ProviderCardReadingView(model: card, provider: usage.provider)
                                .wholeText()
                            ProviderErrorDisclosure(details: failure.details)
                        }
                        .cardBackground()
                        .scrollSection("reading")
                    }
                    if !model.windows.isEmpty {
                        DetailWindowsSection(windows: model.windows, provider: usage.provider)
                            .scrollSection("windows")
                    }
                    if !pace.isEmpty {
                        QuotaPaceSection(series: pace, accent: style.provider(usage.provider)).scrollSection("pace")
                    }
                    if let renews = model.renews {
                        DetailRenewalSection(text: renews).scrollSection("renewal")
                    }
                }
                .opacity(staleMessage == nil ? 1 : StaleBanner.dimmedOpacity)
                if let cost {
                    VStack(alignment: .leading, spacing: 16) {
                        if let costStale = cost.staleMessage {
                            StaleBanner(message: costStale)
                        }
                        ProviderCostSections(cost: cost, provider: usage.provider)
                            .opacity(cost.staleMessage == nil ? 1 : StaleBanner.dimmedOpacity)
                    }
                    .cardColumn(.leading)
                }
                if !model.credits.isEmpty {
                    DetailCreditsSection(credits: model.credits, providerName: model.header.title, now: now)
                        .opacity(staleMessage == nil ? 1 : StaleBanner.dimmedOpacity)
                        .scrollSection("credits")
                        .cardColumn(.trailing)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 48)
        }
    }
}
