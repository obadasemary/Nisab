import Foundation
import NisabCore
import SwiftUI
import Testing
import UIKit
@testable import Nisab

@Suite @MainActor
struct NarrowLayoutImageTests {
    private static let now = Date(timeIntervalSince1970: 1_798_747_200)

    private struct Card {
        let name: String
        let view: AnyView
        let isList: Bool

        init(_ name: String, isList: Bool = false, @ViewBuilder view: () -> some View) {
            self.name = name
            self.view = AnyView(view())
            self.isList = isList
        }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["NISAB_LAYOUT_SAMPLE_DIR"] != nil))
    func writesSamplesWhenAsked() throws {
        let path = try #require(ProcessInfo.processInfo.environment["NISAB_LAYOUT_SAMPLE_DIR"])
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let session = try AppSession.demo(now: Self.now)
        let panes = try limits(session) + details(session) + amounts(session) + alerts(session)
        let costs = try cost(session, defaults: defaults)
        for (sizeName, size) in [("normal", DynamicTypeSize.large), ("largest", .accessibility5)] {
            for width in [334.0, 382, 526] {
                for card in panes {
                    try render(card, width: width, size: size, to: directory.appending(path: "\(card.name)-\(Int(width))-\(sizeName).png"))
                }
            }
            for width in [382.0, 669, 867] {
                for card in costs {
                    try render(card, width: width, size: size, to: directory.appending(path: "\(card.name)-\(Int(width))-\(sizeName).png"))
                }
            }
        }
    }

    private func limits(_ session: AppSession) throws -> [Card] {
        let snapshot = try #require(session.repository.snapshot)
        let codex = try #require(snapshot.providers.first { $0.provider == "codex" })
        let claude = try #require(snapshot.providers.first { $0.provider == "claude" })
        let failedJSON = Data(#"[{"provider":"claude","error":"Cookie expired"}]"#.utf8)
        let failed = try #require(UsageSnapshot(generatedAt: Self.now, cliVersion: "0.0.0", macName: "Example-Mac", usageJSON: failedJSON).providers.first)
        let remembered = ProviderReading(usage: claude, observedAt: Self.now.addingTimeInterval(-90_000))
        return [
            Card("limits-1-header") {
                SyncNowHeader(
                    title: Text("Updated \("5 min") from \(snapshot.macName)"),
                    model: SyncNowModel(availability: .on, status: .noAnswer, isSample: false),
                    onSync: {}
                )
            },
            Card("limits-2-codex") { ProviderCardView(usage: codex, remembered: nil, now: Self.now, isSelected: true, onSelect: {}) },
            Card("limits-3-claude") { ProviderCardView(usage: claude, remembered: nil, now: Self.now, onSelect: {}) },
            Card("limits-4-failed") { ProviderCardView(usage: failed, remembered: remembered, now: Self.now, onSelect: {}) },
        ]
    }

    private func details(_ session: AppSession) throws -> [Card] {
        let data = ProviderPageData(snapshot: session.repository.snapshot, costs: session.costs, now: Self.now)
        let usage = try #require(data.snapshot?.providers.first { $0.provider == "codex" })
        let model = ProviderDetailModel(usage, credits: data.credits["codex"], now: Self.now)
        let cost = try #require(ProviderCostDetailModel(history: data.histories["codex"], usage: usage, staleMessage: nil, now: Self.now))
        let pace = QuotaPace.series(usage: usage, history: session.history.points["codex"] ?? [], capturedAt: Self.now)
        let accent = ProviderStyle.accent("codex")
        let renewal = String(localized: "Plan renews \(DisplayDate.text(Self.now, .monthDayYear, timeZone: .gmt))", locale: DisplayLocale.current)
        return [
            Card("details-1-header") { DetailHeaderSection(header: model.header) },
            Card("details-2-windows") { DetailWindowsSection(windows: model.windows, provider: "codex") },
            Card("details-3-pace") { QuotaPaceSection(series: pace, accent: accent) },
            Card("details-4-renewal") { DetailRenewalSection(text: renewal) },
            Card("details-5-stats") { CostStatsSection(stats: cost.stats, notes: cost.notes) },
            Card("details-6-daily") { CostDailyChartSection(daily: cost.daily, provider: "codex") },
            Card("details-7-recent") { CostWindowsSection(windows: cost.windows) },
            Card("details-8-model") { CostTopModelSection(text: cost.topModel ?? "") },
            Card("details-9-credits") { DetailCreditsSection(credits: model.credits, providerName: model.header.title, now: Self.now) },
        ]
    }

    private func amounts(_ session: AppSession) throws -> [Card] {
        let json = Data(#"[{"provider":"claude","usage":{"providerCost":{"used":127.2,"limit":150,"balance":22.8,"currencyCode":"USD"}}}]"#.utf8)
        let lines = CreditsCard.lines(details: [], credits: ProviderCreditsDecoder.decode(json)["claude"], now: Self.now, locale: DisplayLocale.current)
        #expect(!lines.isEmpty)
        let histories = session.costs.histories(order: ["codex", "claude", "cursor"])
        let spend = MonthlySpend(histories: histories, now: Self.now)
        return [
            Card("amounts-1-extra-usage") { DetailCreditsSection(credits: lines, providerName: "Claude", now: Self.now) },
            Card("amounts-2-over-budget") { BudgetSection(model: BudgetSectionModel(spend: spend, budget: 100)) },
        ]
    }

    private func alerts(_ session: AppSession) throws -> [Card] {
        let rows = session.alerts.days.flatMap(\.events).prefix(3).map { AlertRowModel($0, providers: [], timeZone: .gmt) }
        #expect(!rows.isEmpty)
        return [
            Card("alerts", isList: true) {
                List {
                    Section { ForEach(Array(rows.enumerated()), id: \.offset) { AlertHistoryRow(model: $0.element) } }
                    AlertThresholdsSection(providers: ["codex", "claude"])
                }
                .environment(session.alerts)
            },
        ]
    }

    private func cost(_ session: AppSession, defaults: UserDefaults) throws -> [Card] {
        let histories = session.costs.histories(order: ["codex", "claude", "cursor"])
        let overview = CostOverview(histories: histories, now: Self.now)
        let spend = MonthlySpend(histories: histories, now: Self.now)
        return [CostMeasure.cost, .tokens].map { measure in
            let preferences = CostPreferences(defaults: defaults)
            preferences.measure = measure
            return Card(measure == .cost ? "cost-money" : "cost-tokens") {
                CardColumnsLayoutSample {
                    CostPickers(preferences: preferences, histories: histories)
                    CostContent(model: CostTabModel(overview: overview, measure: measure, staleMessage: nil, errorMessage: nil), measure: measure)
                    BudgetSection(model: BudgetSectionModel(spend: spend, budget: 150)).cardColumn(.leading)
                    TokenHeatmapSection(heatmap: TokenHeatmap(histories: histories, now: Self.now))
                }
            }
        }
    }

    private func render(_ card: Card, width: CGFloat, size: DynamicTypeSize, to file: URL) throws {
        let canvas = card.view
            .padding(card.isList ? 0 : 16)
            .frame(width: width)
            .background(Color(uiColor: .systemBackground))
            .displayEnvironment()
            .environment(AppRouter())
            .environment(\.colorScheme, .light)
            .environment(\.dynamicTypeSize, size)
        let host = UIHostingController(rootView: canvas)
        host.safeAreaRegions = []
        let listHeight: CGFloat = size.isAccessibilitySize ? 6_000 : 1_700
        let height = card.isList ? listHeight : host.sizeThatFits(in: CGSize(width: width, height: CGFloat.greatestFiniteMagnitude)).height
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: width, height: height)
        window.rootViewController = host
        window.overrideUserInterfaceStyle = .light
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { context in
            if height > 2_000 {
                host.view.layer.render(in: context.cgContext)
            } else {
                #expect(host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true))
            }
        }
        try #require(image.pngData()).write(to: file)
    }
}

private struct CardColumnsLayoutSample<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        CardColumnsLayout(stacks: typeSize.isAccessibilitySize) { content }
    }
}
