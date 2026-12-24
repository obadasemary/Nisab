import Foundation

@MainActor
enum CostTabRefresh {
    static func run(snapshots: SnapshotRepository, costs: CostRepository, force: Bool) async {
        if force || snapshots.snapshot == nil {
            await snapshots.refresh()
        }
        let providers = snapshots.snapshot?.providers.map(\.provider) ?? []
        await costs.refresh(providers: providers, force: force)
    }
}
