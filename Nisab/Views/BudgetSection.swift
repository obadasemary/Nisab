import NisabCore
import SwiftUI

struct BudgetSectionModel: Equatable {
    let headline: String
    let detail: String
    let fraction: Double
    let level: BudgetStatus.Level
    let accessibilityLabel: String

    init(spend: MonthlySpend, budget: Double) {
        let status = BudgetStatus(spend: spend, budget: budget)
        let spent = CostFormatter.currency(spend.spent)
        let limit = CostFormatter.currency(budget)
        headline = String(localized: "\(spent) of \(limit)", locale: DisplayLocale.current, comment: "Money spent, then the monthly budget")
        level = status.level
        fraction = min(max(status.fraction, 0), 1)

        var parts: [String] = []
        if status.level == .over {
            let excess = CostFormatter.currency(spend.spent - budget)
            parts.append(String(localized: "\(excess) over budget", locale: DisplayLocale.current, comment: "Money spent above the monthly budget"))
        } else {
            let percent = DisplayText.percent(String(Int((status.fraction * 100).rounded())))
            parts.append(String(localized: "\(percent) used", locale: DisplayLocale.current, comment: "A percentage, such as 42%"))
            if let projected = spend.projected {
                parts.append(String(localized: "on track for \(CostFormatter.currency(projected))", locale: DisplayLocale.current, comment: "Expected spend by the end of the month"))
            }
        }
        if let through = spend.dataThroughDay.flatMap(Self.dayText) {
            parts.append(String(localized: "data through \(through)", locale: DisplayLocale.current, comment: "The last day in the data"))
        }
        detail = DisplayText.joined(parts, .dot)
        accessibilityLabel = String(
            localized: "Monthly budget, \(headline), \(detail)",
            locale: DisplayLocale.current,
            comment: "Read by VoiceOver: money spent of the budget, then details"
        )
    }

    private static func dayText(_ key: String) -> String? {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.timeZone = .gmt
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: key) else { return nil }
        return DisplayDate.text(date, .monthDay, timeZone: .gmt)
    }
}

struct BudgetSection: View {
    let model: BudgetSectionModel

    static func breakingBeforeAmounts(_ text: String) -> String {
        text.replacingOccurrences(of: #"(?<=[\p{Han}\p{Hiragana}\p{Katakana}])\$"#, with: "\n\\$", options: .regularExpression)
    }

    private var tint: Color {
        switch model.level {
        case .under: .green
        case .projectedOver: .orange
        case .over: .red
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Monthly budget")
                .font(.subheadline.weight(.medium))
            ProgressView(value: model.fraction)
                .tint(tint)
            ViewThatFits(in: .horizontal) {
                Text(model.headline)
                Text(Self.breakingBeforeAmounts(model.headline))
            }
            .font(.title3.weight(.semibold))
            .monospacedDigit()
            Text(model.detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .detailCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.accessibilityLabel)
    }
}
