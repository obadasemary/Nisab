import Foundation
import NisabCore

struct DemoData: Sendable {
    let snapshot: UsageSnapshot
    let heartbeat: Heartbeat
    let history: [HistoryPoint]
    let costs: [CostHistory]
    let alerts: [AlertEvent]
    let settings: AlertSettings

    static let providers = ["codex", "claude", "cursor"]
    static let fiveProviders = ["codex", "claude", "cursor", "gemini", "antigravity"]

    static func shownProviders(arguments: [String] = ProcessInfo.processInfo.arguments) -> [String] {
        #if DEBUG
        if arguments.contains("-NisabFiveSampleProviders") { return fiveProviders }
        #endif
        return providers
    }

    init(
        now: Date, calendar: Calendar = .current, locale: Locale = DisplayLocale.current, providers: [String] = Self.shownProviders()
    ) {
        let labels = Labels(locale: locale)
        snapshot = Self.snapshot(at: now, anchor: now, labels: labels, providers: providers)
        heartbeat = Heartbeat(lastSeenAt: now, macName: labels.mac, helperVersion: "1.0", lastError: nil, cliVersion: "0.18.0")
        history = (0...96).flatMap { hour in
            let date = now.addingTimeInterval(Double(hour - 96) * 3600)
            return Self.snapshot(at: date, anchor: now, labels: labels, providers: providers).providers.map { HistoryPoint($0, capturedAt: date) }
        }
        costs = Self.providers.enumerated().map {
            Self.cost(provider: $0.element, index: $0.offset, now: now, calendar: calendar)
        }
        settings = AlertSettings(updatedAt: now)
        alerts = (1...3).flatMap { daysAgo in
            let date = now.addingTimeInterval(-Double(daysAgo) * 86400)
            let snapshot = Self.snapshot(at: date, anchor: date, labels: labels, alert: true)
            return AlertRules.evaluate(snapshot, previous: [:], settings: AlertSettings())
                .filter { $0.event.kind == .sessionThreshold }.map(\.event)
        }
    }

    private struct Labels {
        let mac: String
        let plan: String
        let accountTitle: String
        let account: String

        init(locale: Locale) {
            mac = String(localized: LocalizedStringResource("Sample Mac", locale: locale, comment: "The name of the Mac in the sample data"))
            plan = String(localized: LocalizedStringResource("Sample plan", locale: locale, comment: "The name of the subscription in the sample data"))
            accountTitle = String(localized: LocalizedStringResource("Account", locale: locale))
            account = String(localized: LocalizedStringResource("Sample account", locale: locale, comment: "The name of the account in the sample data"))
        }
    }

    private struct Reading: Encodable {
        let provider: String
        let source = "sample"
        let usage: Usage
        let pace: Paces
        let resetCredits: ResetCredits?
    }

    private struct Usage: Encodable {
        let updatedAt: Date
        let primary: RateWindow?
        let secondary: RateWindow
        let identity: Identity
        let details: [DetailSection]

        init(updatedAt: Date, primary: RateWindow?, secondary: RateWindow, labels: Labels) {
            self.updatedAt = updatedAt
            self.primary = primary
            self.secondary = secondary
            identity = Identity(loginMethod: labels.plan, accountOrganization: "Sample workspace")
            details = [DetailSection(title: "Plan", rows: [DetailRow(label: labels.accountTitle, value: labels.account)])]
        }
    }

    private struct Paces: Encodable {
        let primary: Pace?
        let secondary: Pace?
    }

    private static func snapshot(at date: Date, anchor: Date, labels: Labels, providers: [String] = Self.providers, alert: Bool = false) -> UsageSnapshot {
        let readings = providers.enumerated().map { index, provider in
            let sessionReset = anchor.addingTimeInterval(2 * 3600)
            let weeklyReset = anchor.addingTimeInterval(72 * 3600)
            let elapsedHours = date.timeIntervalSince(anchor) / 3600
            let primary = elapsedHours >= -3 ? RateWindow(
                usedPercent: (alert ? 85 : [42.0, 67, 83, 35, 18][index]) * (elapsedHours + 3) / 3,
                resetsAt: sessionReset, windowMinutes: 300
            ) : nil
            let secondary = RateWindow(
                usedPercent: [58.0, 72, 46, 40, 27][index] * (elapsedHours + 96) / 96,
                resetsAt: weeklyReset, windowMinutes: 10080
            )
            return Reading(
                provider: provider, usage: Usage(updatedAt: date, primary: primary, secondary: secondary, labels: labels),
                pace: Paces(primary: primary.flatMap { LocalPace.estimate($0, now: date) }, secondary: LocalPace.estimate(secondary, now: date)),
                resetCredits: provider == "codex" ? ResetCredits(available: 2, nextExpiresAt: anchor.addingTimeInterval(5 * 86400)) : nil
            )
        }
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.sortedKeys]
            return try UsageSnapshot(
                generatedAt: date, cliVersion: "0.18.0", macName: labels.mac, usageJSON: encoder.encode(readings)
            )
        } catch {
            preconditionFailure("Invalid sample usage: \(error)")
        }
    }

    private static func cost(provider: String, index: Int, now: Date, calendar: Calendar) -> CostHistory {
        let today = calendar.startOfDay(for: now)
        let costCalendar = CostCalendar(timeZone: calendar.timeZone)
        let models = [["gpt-5.2", "gpt-5.1-mini"], ["claude-opus-4-5", "claude-sonnet-4-5"], ["composer-1", "gpt-5.2"]][index]
        let daily = (0..<365).map { offset -> CostDay in
            guard let date = calendar.date(byAdding: .day, value: offset - 364, to: today) else {
                preconditionFailure("Invalid sample day")
            }
            let weekday = calendar.component(.weekday, from: date)
            let units = (offset + index * 3) % 13 == 0 ? 0 : (weekday == 1 || weekday == 7 ? 2 : 7) + (offset * 7 + index * 11) % 23
            let tokens = units * (index + 2) * 4000
            let cents = units * (index + 2) * 3
            let firstTokens = tokens * 3 / 4
            let firstCost = Double(cents * 3 / 4) / 100
            let totalCost = Double(cents) / 100
            return CostDay(
                date: costCalendar.dayKey(for: date), inputTokens: tokens / 2, outputTokens: tokens / 4,
                cacheReadTokens: tokens / 4, totalTokens: tokens, totalCost: totalCost,
                modelBreakdowns: [
                    ModelCost(modelName: models[0], cost: firstCost, totalTokens: firstTokens),
                    ModelCost(modelName: models[1], cost: totalCost - firstCost, totalTokens: tokens - firstTokens)
                ]
            )
        }
        let totals = CostTotals(
            inputTokens: daily.reduce(0) { $0 + ($1.inputTokens ?? 0) },
            outputTokens: daily.reduce(0) { $0 + ($1.outputTokens ?? 0) },
            cacheReadTokens: daily.reduce(0) { $0 + ($1.cacheReadTokens ?? 0) },
            totalTokens: daily.reduce(0) { $0 + ($1.totalTokens ?? 0) },
            totalCost: daily.reduce(0) { $0 + ($1.totalCost ?? 0) }
        )
        return CostHistory(cost: ProviderCost(
            provider: provider, source: "sample", updatedAt: now, currencyCode: "USD", historyDays: 365,
            sessionTokens: daily.last?.totalTokens, sessionCostUSD: daily.last?.totalCost,
            last30DaysTokens: daily.suffix(30).reduce(0) { $0 + ($1.totalTokens ?? 0) },
            last30DaysCostUSD: daily.suffix(30).reduce(0) { $0 + ($1.totalCost ?? 0) },
            historyCoverageIsEstablished: true, totals: totals, daily: daily
        ), capturedAt: now, timeZone: calendar.timeZone)
    }
}
