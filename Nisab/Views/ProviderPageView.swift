import NisabCore
import SwiftUI

struct ProviderPageData {
    let snapshot: UsageSnapshot?
    let histories: [String: CostHistory]
    let credits: [String: ProviderCredits]
    let now: Date

    @MainActor
    init(snapshot: UsageSnapshot?, costs: CostRepository, now: Date) {
        self.snapshot = snapshot
        histories = Dictionary(uniqueKeysWithValues: costs.histories(order: []).map { ($0.provider, $0) })
        credits = snapshot.map { ProviderCreditsDecoder.decode($0.usageJSON) } ?? [:]
        self.now = now
    }
}

struct ProviderPageView: View {
    @Environment(SnapshotRepository.self) private var repository
    @Environment(CostRepository.self) private var costs
    @Environment(HistoryRepository.self) private var history

    let provider: String
    let data: ProviderPageData
    let places: ScrollPlaces
    let isWide: Bool
    var showsStaleBanner = true

    var body: some View {
        if let usage = data.snapshot?.providers.first(where: { $0.provider == provider }) {
            ProviderDetailView(
                usage: usage,
                remembered: repository.lastHealthyReadings[provider],
                cost: ProviderCostDetailModel(
                    history: data.histories[provider],
                    usage: usage,
                    staleMessage: costs.staleMessage(order: [provider], now: data.now),
                    now: data.now
                ),
                pace: QuotaPace.series(
                    usage: usage,
                    history: history.points[provider] ?? [],
                    capturedAt: data.snapshot?.generatedAt ?? data.now
                ),
                credits: data.credits[provider],
                now: data.now,
                staleMessage: repository.staleMessage,
                showsStaleBanner: showsStaleBanner,
                places: places,
                isWide: isWide
            )
        }
    }
}

struct ProviderPane: View {
    @Environment(DemoMode.self) private var demoMode
    @Environment(SnapshotRepository.self) private var repository
    @Environment(CostRepository.self) private var costs
    @Environment(HistoryRepository.self) private var history
    @Environment(AppRouter.self) private var router

    let provider: String
    let tab: AppRouter.Tab
    var showsStaleBanner = true

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            ProviderPageView(
                provider: provider,
                data: ProviderPageData(snapshot: repository.snapshot, costs: costs, now: demoMode.displayDate(at: context.date)),
                places: router.places(in: tab),
                isWide: true,
                showsStaleBanner: showsStaleBanner
            )
            .id(provider)
        }
        .task(id: repository.snapshot?.generatedAt) {
            await history.refresh(usages: repository.snapshot?.providers ?? [])
        }
    }
}
