import NisabCore
import SwiftUI

struct CostView: View {
    @Environment(DemoMode.self) private var demoMode
    @Environment(SnapshotRepository.self) private var repository
    @Environment(CostRepository.self) private var costs
    @Environment(BudgetStore.self) private var budget
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @Environment(CostPreferences.self) private var preferences
    @Environment(AppRouter.self) private var router
    @State private var usesColumns = false

    private var order: [String] {
        repository.snapshot?.providers.map(\.provider) ?? []
    }

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                let now = demoMode.displayDate(at: context.date)
                let histories = costs.histories(order: order)
                let overview = CostOverview(histories: histories, now: now, days: preferences.range.effective(histories: histories).days)
                let spend = MonthlySpend(histories: histories, now: now)
                let heatmap = TokenHeatmap(histories: histories, now: now)
                let tab = CostTabModel(
                    overview: overview,
                    measure: preferences.measure,
                    staleMessage: costs.namedStaleMessage(order: order, now: now),
                    errorMessage: costs.errorMessage
                )
                PlacedScrollView(.cost, places: router.places(in: .cost), isWide: usesColumns) {
                    CardColumnsLayout(stacks: dynamicTypeSize.isAccessibilitySize) {
                        ForEach(Array(tab.banners.enumerated()), id: \.offset) { StaleBanner(message: $0.element) }
                        CostPickers(preferences: preferences, histories: histories).scrollSection("pickers")
                        if tab.isEmpty {
                            CostEmptyState(message: tab.emptyMessage)
                        } else {
                            CostContent(model: tab, measure: preferences.measure)
                            if let monthlyBudget = budget.monthlyBudget, !spend.isEmpty {
                                BudgetSection(model: BudgetSectionModel(spend: spend, budget: monthlyBudget))
                                    .scrollSection("budget")
                                    .cardColumn(.leading)
                            }
                        }
                        if tab.showsHistory, !heatmap.isEmpty {
                            TokenHeatmapSection(heatmap: heatmap).scrollSection("heatmap")
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                    .onGeometryChange(for: Bool.self) { [stacks = dynamicTypeSize.isAccessibilitySize] in
                        CardColumnsLayout.usesColumns(width: $0.size.width - 32, stacks: stacks)
                    } action: {
                        usesColumns = $0
                    }
                }
            }
            .refreshable {
                await CostTabRefresh.run(snapshots: repository, costs: costs, force: true)
            }
            .demoBar()
            .navigationTitle(String(localized: "cost.title", defaultValue: "Cost", locale: DisplayLocale.current, comment: "Tab and screen title"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { ShareToolbarButton(colorScheme: colorScheme) }
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active, !demoMode.isOn else { return }
            await CostTabRefresh.run(snapshots: repository, costs: costs, force: false)
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: LimitsView.refreshInterval)
                } catch {
                    return
                }
                await CostTabRefresh.run(snapshots: repository, costs: costs, force: false)
            }
        }
    }
}
