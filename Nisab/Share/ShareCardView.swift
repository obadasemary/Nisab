import NisabCore
import SwiftUI

struct ShareCardView: View {
    static let size = CGSize(width: 1200, height: 630)
    static let maxRows = 4

    let snapshot: ShareSnapshot
    let isSample: Bool

    nonisolated static func sampleMark(locale: Locale) -> String {
        String(localized: "Sample data", locale: locale)
    }

    static func capitals(_ text: String, locale: Locale) -> String {
        text.uppercased(with: locale)
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Spacer(minLength: 20)
            hero
            Spacer(minLength: 20)
            Rectangle()
                .fill(.primary.opacity(0.12))
                .frame(height: 1)
            Spacer(minLength: 20)
            HStack(alignment: .top, spacing: 56) {
                subscriptions
                models
            }
            Spacer(minLength: 20)
            footer
        }
        .padding(.horizontal, 52)
        .padding(.vertical, 34)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(colorScheme == .dark ? Color(white: 0.09) : .white)
        .foregroundStyle(.primary)
        .fontDesign(.rounded)
    }

    private var header: some View {
        HStack(alignment: .center) {
            HStack(spacing: 12) {
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach([14.0, 22.0, 30.0], id: \.self) { height in
                        RoundedRectangle(cornerRadius: 2.5)
                            .fill(ProviderStyle.accent("claude"))
                            .frame(width: 7, height: height)
                    }
                }
                .frame(height: 30, alignment: .bottom)
                .environment(\.layoutDirection, .leftToRight)
                Text(verbatim: "Nisab")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
            }
            Spacer()
            if isSample {
                Text(verbatim: Self.sampleMark(locale: locale))
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 6)
                    .background(Color(red: 1, green: 0.8, blue: 0), in: .capsule)
            }
            Text("AI USAGE SNAPSHOT")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .tracking(locale.isArabic ? 0 : 1.4)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .overlay(Capsule().stroke(.secondary.opacity(0.5), lineWidth: 1))
        }
    }

    private var hero: some View {
        HStack(alignment: .bottom, spacing: 40) {
            VStack(alignment: .leading, spacing: 4) {
                ShareSectionLabel(text: String(
                    localized: "TRACKED TOKENS · \(Self.capitals(snapshot.rangeText, locale: locale))", locale: locale, comment: "Share image, followed by the period"
                ))
                Text(verbatim: snapshot.tokensText)
                    .font(.system(size: 104, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 6) {
                ShareSectionLabel(text: String(
                    localized: "EST. SPEND · \(Self.capitals(snapshot.rangeText, locale: locale))", locale: locale, comment: "Share image, estimated spend, followed by the period"
                ))
                Text(verbatim: snapshot.spendText)
                    .font(.system(size: 44, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(verbatim: snapshot.subscriptionSummary)
                    .font(.system(size: 18, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            .frame(width: 390, alignment: .leading)
            .padding(.bottom, 12)
        }
    }

    private var subscriptions: some View {
        VStack(alignment: .leading, spacing: 14) {
            ShareColumnHeader(
                title: String(localized: "SUBSCRIPTIONS", locale: locale, comment: "Share image heading"),
                detail: String(localized: "\(snapshot.subscriptions.count) CONNECTED", locale: locale, comment: "Share image, number of subscriptions")
            )
            ForEach(Array(snapshot.subscriptions.prefix(Self.maxRows).enumerated()), id: \.offset) { index, row in
                HStack(spacing: 12) {
                    Circle()
                        .fill(ProviderStyle.accent(row.providerKey))
                        .frame(width: 10, height: 10)
                    ShareRank(index: index)
                    HStack(spacing: 6) {
                        Text(verbatim: DisplayText.isolated(row.name, locale: locale)).fontWeight(.semibold)
                        if let plan = row.plan {
                            Text(verbatim: "· \(DisplayText.isolated(plan, locale: locale))").foregroundStyle(.secondary)
                        }
                    }
                    .lineLimit(1)
                    Spacer(minLength: 12)
                    Text(verbatim: row.detail)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .layoutPriority(1)
                }
                .font(.system(size: 20, design: .rounded))
            }
            if snapshot.subscriptions.count > Self.maxRows {
                let hidden = snapshot.subscriptions.count - Self.maxRows
                Text(verbatim: String(localized: "+\(hidden) more", locale: locale, comment: "Share image, subscriptions that do not fit"))
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var models: some View {
        VStack(alignment: .leading, spacing: 14) {
            ShareColumnHeader(
                title: String(localized: "TOP MODELS", locale: locale, comment: "Share image heading"),
                detail: Self.capitals(snapshot.modelsDetail, locale: locale)
            )
            if snapshot.topModels.isEmpty {
                Text(verbatim: snapshot.modelsEmptyText)
                    .font(.system(size: 18, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            ForEach(Array(snapshot.topModels.enumerated()), id: \.offset) { index, model in
                HStack(spacing: 12) {
                    ShareRank(index: index)
                    HStack(spacing: 8) {
                        Text(verbatim: DisplayText.isolated(model.name, locale: locale)).fontWeight(.semibold)
                        Text(verbatim: model.providerNames).foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 12)
                    Text(verbatim: model.detail)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .layoutPriority(1)
                }
                .font(.system(size: 20, design: .rounded))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footer: some View {
        HStack {
            Label("AGGREGATE ONLY · NO ACCOUNT DETAILS", systemImage: "lock.fill")
            Spacer()
            Text(verbatim: String(
                localized: "DATA THROUGH \(Self.capitals(snapshot.dataThroughText, locale: locale))", locale: locale, comment: "Share image, the last day in the data"
            ))
        }
        .font(.system(size: 13, weight: .semibold, design: .rounded))
        .tracking(locale.isArabic ? 0 : 1.2)
        .foregroundStyle(.secondary)
    }
}

private struct ShareSectionLabel: View {
    let text: String

    @Environment(\.locale) private var locale

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: 14, weight: .semibold, design: .rounded))
            .tracking(locale.isArabic ? 0 : 1.4)
            .foregroundStyle(.secondary)
    }
}

private struct ShareColumnHeader: View {
    let title: String
    let detail: String

    var body: some View {
        HStack {
            ShareSectionLabel(text: title)
            Spacer()
            ShareSectionLabel(text: detail)
        }
    }
}

private struct ShareRank: View {
    let index: Int

    var body: some View {
        Text(verbatim: String(format: "%02d", index + 1))
            .monospacedDigit()
            .foregroundStyle(.secondary)
    }
}
