import NisabCore
import SwiftUI

struct BannerMessage: Equatable {
    let text: String
    let details: String?

    init(text: String, details: String? = nil) {
        self.text = text
        self.details = details
    }
}

enum LimitsScreen: Equatable {
    case checklist(PhoneSetup)
    case waiting
    case cards(UsageSnapshot)

    init(snapshot: UsageSnapshot?, heartbeat: Heartbeat?, setupCompleted: Bool) {
        if !setupCompleted {
            self = .checklist(PhoneSetup(heartbeat: heartbeat, snapshot: snapshot))
        } else if let snapshot {
            self = .cards(snapshot)
        } else {
            self = .waiting
        }
    }

    var refreshInterval: Duration {
        if case .checklist = self { return .seconds(10) }
        return LimitsView.refreshInterval
    }

    func bannerMessages(state: SnapshotRepository.State, heartbeat: Heartbeat?, staleMessage: String?) -> [BannerMessage] {
        var messages: [BannerMessage] = []
        if case .error(let message) = state {
            messages.append(BannerMessage(text: message))
        }
        if let heartbeat {
            if let error = heartbeat.lastError, !error.isEmpty {
                let error = HelperError(wireText: error)
                if !duplicatesSetupHint(error) {
                    messages.append(BannerMessage(text: error.text(), details: error.details()))
                }
            }
            if let banner = CompatibilityText.banner(heartbeat) {
                messages.append(BannerMessage(text: banner))
            }
        }
        if let staleMessage {
            messages.append(BannerMessage(text: staleMessage))
        }
        return messages
    }

    private func duplicatesSetupHint(_ error: HelperError) -> Bool {
        guard case .checklist = self else { return false }
        return error == .codexBarMissing
    }
}

struct LimitsView: View {
    @Environment(SnapshotRepository.self) private var repository
    @Environment(CostRepository.self) private var costs
    @Environment(HistoryRepository.self) private var history
    @Environment(RemoteRepository.self) private var remote
    @Environment(DemoMode.self) private var demoMode
    @Environment(AppRouter.self) private var router
    @Environment(SetupProgress.self) private var setupProgress
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var isChoosingFollowed = false

    nonisolated static let refreshInterval: Duration = .seconds(60)

    var body: some View {
        GeometryReader { proxy in
            panes(listWidth: listWidth(available: proxy.size.width, fold: proxy.fold), fold: proxy.fold)
        }
        .sheet(isPresented: $isChoosingFollowed) {
            FollowSheet(follow: demoMode.activeSession.follow, providers: providerOrder)
                .sheetTheme()
                .displayEnvironment()
        }
        .onChange(of: providerOrder) { _, providers in
            if let selected = router.limitsPath.first, !providers.contains(selected) {
                router.limitsPath = []
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active, !demoMode.isOn else { return }
            await refreshWhileActive()
        }
        .task(id: scenePhase == .active && remote.isWaiting) {
            guard scenePhase == .active, remote.isWaiting else { return }
            await remote.follow()
        }
    }

    private func listWidth(available: CGFloat, fold: ClosedRange<CGFloat>?) -> CGFloat? {
        guard sizeClass == .regular, case .cards = screen else { return nil }
        return PaneWidths.list(available: available, isAccessibilitySize: dynamicTypeSize.isAccessibilitySize, fold: fold)
    }

    private func panes(listWidth: CGFloat?, fold: ClosedRange<CGFloat>?) -> some View {
        let isWide = listWidth != nil
        let selected = isWide ? router.limitsSelection(providers: providerOrder) : nil
        return ProviderSplitView(title: "Limits", listWidth: listWidth, fold: fold, path: router.listPathBinding(in: .limits, isWide: isWide)) {
            list(selected: selected)
                .demoBar(isShown: !isWide)
                .toolbar {
                    if !isWide {
                        ToolbarItem(placement: .topBarTrailing) { ShareToolbarButton(colorScheme: colorScheme) }
                    }
                }
                .navigationDestination(for: String.self) { provider in
                    ProviderPagerView(initialProvider: provider, tab: .limits)
                        .id(router.openCount)
                }
        } detail: {
            if let selected {
                ProviderPane(provider: selected, tab: .limits, showsStaleBanner: false)
                    .id(router.openCount(in: .limits))
                    .navigationTitle(ProviderCardModel.title(for: selected))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) { ShareToolbarButton(colorScheme: colorScheme) }
                    }
            }
        }
        .onChange(of: isWide, initial: true) { router.setWide(isWide, in: .limits, providers: providerOrder) }
        .onChange(of: isWide) { if router.selection == .limits { ShareSheet.close() } }
    }

    private func list(selected: String?) -> some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    content(selected: selected, now: demoMode.displayDate(at: context.date))
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
                .frame(maxWidth: contentWidth)
                .frame(maxWidth: .infinity)
            }
            .themeScreen()
        }
        .refreshable {
            await repository.refresh()
            startRemoteRefresh()
            await costs.refresh(providers: providerOrder, force: true)
            await history.refresh(usages: repository.snapshot?.providers ?? [], force: true)
        }
    }

    private var contentWidth: CGFloat {
        sizeClass == .regular ? 600 : .infinity
    }

    private var screen: LimitsScreen {
        demoMode.limitsScreen(setupProgress: setupProgress)
    }

    private func refreshWhileActive() async {
        let clock = ContinuousClock()
        while !Task.isCancelled {
            await repository.refresh()
            startRemoteRefresh()
            await costs.refresh(providers: providerOrder)
            startHistoryRefresh()

            let lastRefresh = clock.now
            do {
                repeat {
                    try await clock.sleep(until: lastRefresh + screen.refreshInterval)
                } while clock.now < lastRefresh + screen.refreshInterval
            } catch {
                return
            }
        }
    }

    private func startRemoteRefresh() {
        let remote = remote
        Task { await remote.refresh() }
    }

    private func startHistoryRefresh() {
        let history = history
        let usages = repository.snapshot?.providers ?? []
        Task { await history.refresh(usages: usages) }
    }

    private var providerOrder: [String] {
        repository.snapshot?.providers.map(\.provider) ?? []
    }

    @ViewBuilder
    private func content(selected: String?, now: Date) -> some View {
        let screen = screen
        if case .cards(let snapshot) = screen {
            header(snapshot, now: now)
            FollowButton(follow: demoMode.activeSession.follow) { isChoosingFollowed = true }
        }
        let messages = screen.bannerMessages(state: repository.state, heartbeat: repository.heartbeat, staleMessage: repository.staleMessage)
        ForEach(Array(messages.enumerated()), id: \.offset) { StaleBanner(message: $0.element.text, details: $0.element.details) }
        switch screen {
        case .checklist(let setup):
            SetupChecklistView(model: SetupChecklistModel(setup: setup))
        case .waiting:
            ContentUnavailableView(
                "No limits yet",
                systemImage: "gauge.with.dots.needle.50percent",
                description: Text("Waiting for new numbers from your Mac.")
            )
        case .cards(let snapshot):
            ForEach(snapshot.providers, id: \.provider) { usage in
                ProviderCardView(
                    usage: usage,
                    remembered: repository.lastHealthyReadings[usage.provider],
                    now: now,
                    isDimmed: repository.isStale,
                    isSelected: usage.provider == selected,
                    onSelect: selected == nil ? nil : { router.select(usage.provider, in: .limits, shown: selected) }
                )
            }
        }
    }

    private func header(_ snapshot: UsageSnapshot, now: Date) -> some View {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = DisplayLocale.current
        let relative = formatter.localizedString(for: snapshot.generatedAt, relativeTo: now)
        return SyncNowHeader(
            title: Text("Updated \(relative) from \(snapshot.macName)", comment: "Time since the update, such as 5 minutes ago, then the name of the Mac"),
            model: SyncNowModel(availability: remote.availability, status: remote.status, isSample: demoMode.isOn),
            onSync: { Task { await remote.syncNow() } }
        )
    }
}
