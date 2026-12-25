import NisabCore
import SwiftUI

struct ProviderPagerView: View {
    @Environment(DemoMode.self) private var demoMode
    @Environment(SnapshotRepository.self) private var repository
    @Environment(CostRepository.self) private var costs
    @Environment(HistoryRepository.self) private var history
    @Environment(AppRouter.self) private var router
    @State private var selection: String
    private let tab: AppRouter.Tab

    init(initialProvider: String, tab: AppRouter.Tab) {
        self.tab = tab
        _selection = State(initialValue: initialProvider)
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let data = ProviderPageData(snapshot: repository.snapshot, costs: costs, now: demoMode.displayDate(at: context.date))
            TabView(selection: $selection) {
                ForEach(data.snapshot?.providers ?? [], id: \.provider) { usage in
                    ProviderPageView(provider: usage.provider, data: data, places: router.places(in: tab), isWide: false)
                        .tag(usage.provider)
                }
            }
            .tabViewStyle(.page)
        }
        .task(id: repository.snapshot?.generatedAt) {
            await history.refresh(usages: repository.snapshot?.providers ?? [])
        }
        .onChange(of: selection) { _, provider in
            router.notePaged(provider, in: tab)
        }
        .demoBar()
        .navigationTitle(ProviderCardModel.title(for: selection))
        .navigationBarTitleDisplayMode(.inline)
    }
}
