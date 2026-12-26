import NisabCore
import SwiftUI

struct WindowRow: Equatable {
    let label: String
    let usedPercent: Double
    let countdown: String?
}

struct ProviderCardModel {
    struct Failure: Equatable {
        let message: String
        let details: String
        let lastUpdated: String?
    }

    let title: String
    let plan: String?
    let rows: [WindowRow]
    let pace: PaceText?
    let failure: Failure?

    init(_ usage: ProviderUsage, remembered: ProviderReading? = nil, now: Date) {
        title = Self.title(for: usage.provider)
        plan = usage.identity?.loginMethod ?? (usage.error == nil ? nil : remembered?.usage.identity?.loginMethod)
        let reading: ProviderUsage?
        if let error = usage.error {
            reading = remembered?.usage
            failure = Failure(
                message: ProviderErrorText.message(providerTitle: title, rawError: error),
                details: error,
                lastUpdated: remembered.map { Self.lastUpdated($0.observedAt, now: now) }
            )
        } else {
            reading = usage
            failure = nil
        }
        guard let reading else {
            rows = []
            pace = nil
            return
        }

        let primary = Self.visibleWindow(reading.primary, isOld: failure != nil, now: now)
        let secondary = Self.visibleWindow(reading.secondary, isOld: failure != nil, now: now)
        let isOld = failure != nil
        rows = reading.limitWindows.compactMap { limit in
            Self.visibleWindow(limit.window, isOld: isOld, now: now).map { Self.row(limit.label, $0, now: now) }
        }
        let primaryPace = failure == nil || primary != nil ? reading.primaryPace : nil
        let secondaryPace = failure == nil || secondary != nil ? reading.secondaryPace : nil
        pace = PaceTextBuilder.text(for: secondaryPace ?? primaryPace, now: now)
    }

    private static func visibleWindow(_ window: RateWindow?, isOld: Bool, now: Date) -> RateWindow? {
        if isOld, let resetsAt = window?.resetsAt, resetsAt <= now { return nil }
        return window
    }

    private static func lastUpdated(_ date: Date, now: Date) -> String {
        let timestamp = ReadingTimestamp(date, now: now)
        if let day = timestamp.day {
            return String(localized: "Last updated \(day) at \(timestamp.time)", locale: DisplayLocale.current, comment: "A date, then a time")
        }
        return String(localized: "Last updated \(timestamp.time)", locale: DisplayLocale.current, comment: "A time today")
    }

    private static func row(_ label: String, _ window: RateWindow, now: Date) -> WindowRow {
        WindowRow(
            label: WindowLabel.text(label),
            usedPercent: window.usedPercent,
            countdown: window.resetsAt.map { CountdownFormatter.resets($0, now: now) }
        )
    }

    static func title(for provider: String) -> String {
        provider.prefix(1).uppercased() + provider.dropFirst()
    }
}

struct ProviderCardView: View {
    let usage: ProviderUsage
    let remembered: ProviderReading?
    let now: Date
    var isDimmed = false
    var isSelected = false
    var onSelect: (() -> Void)?

    var body: some View {
        let model = ProviderCardModel(usage, remembered: remembered, now: now)
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if let onSelect {
                    Button(action: onSelect) { summary(model) }
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                } else {
                    NavigationLink(value: usage.provider) { summary(model) }
                }
            }
            .buttonStyle(.plain)
            .wholeText()
            if let failure = model.failure {
                ProviderErrorDisclosure(details: failure.details)
                    .padding([.horizontal, .bottom], 16)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .opacity(isDimmed ? StaleBanner.dimmedOpacity : 1)
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(ProviderStyle.accent(usage.provider), lineWidth: 2)
                    .allowsHitTesting(false)
            }
        }
    }

    private func summary(_ model: ProviderCardModel) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ProviderTitleRow(title: model.title, plan: model.plan.map { DisplayText.isolated($0) }, titleFont: .headline, planFont: .caption)
            ProviderCardReadingView(model: model, provider: usage.provider)
        }
        .padding(16)
        .contentShape(Rectangle())
    }
}

struct ProviderTitleRow: View {
    let title: String
    let plan: String?
    let titleFont: Font
    let planFont: Font
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        layout {
            Text(title).font(titleFont)
            if !typeSize.isAccessibilitySize { Spacer() }
            if let plan {
                Text(plan)
                    .font(planFont)
                    .foregroundStyle(.secondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct ProviderCardReadingView: View {
    let model: ProviderCardModel
    let provider: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let isOld = model.failure != nil
        ForEach(Array(model.rows.enumerated()), id: \.offset) { _, row in
            WindowBarView(row: row, accent: isOld ? .secondary : ProviderStyle.accent(provider))
                .foregroundStyle(isOld ? Color.secondary : Color.primary)
        }
        if let pace = model.pace {
            PaceLabel(pace: pace, isOld: isOld)
        }
        if let failure = model.failure {
            if let lastUpdated = failure.lastUpdated {
                Text(lastUpdated)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Group {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 4) {
                        Image(systemName: "exclamationmark.circle").accessibilityHidden(true)
                        Text(failure.message)
                    }
                } else {
                    Label(failure.message, systemImage: "exclamationmark.circle")
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct ProviderErrorDisclosure: View {
    let details: String

    var body: some View {
        DisclosureGroup("Details") {
            RawEnglishText(text: details)
                .wholeText()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }
}

struct RawEnglishText: View {
    let text: String

    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.multilineTextAlignment) private var alignment

    var body: some View {
        Text(verbatim: text)
            .textSelection(.enabled)
            .multilineTextAlignment(layoutDirection == .rightToLeft ? .leading : alignment)
            .environment(\.layoutDirection, .leftToRight)
    }
}
