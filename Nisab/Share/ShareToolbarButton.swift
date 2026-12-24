import NisabCore
import SwiftUI

struct ShareToolbarButton: View {
    @Environment(DemoMode.self) private var demoMode
    @Environment(SnapshotRepository.self) private var repository
    @Environment(CostRepository.self) private var costs
    @Environment(CostPreferences.self) private var preferences

    let colorScheme: ColorScheme

    @MainActor
    static func shareSnapshot(snapshot: UsageSnapshot?, costs: CostRepository, now: Date, range: CostRange = .month) -> ShareSnapshot? {
        let histories = costs.histories(order: snapshot?.providers.map(\.provider) ?? [])
        return ShareSnapshot.make(
            snapshot: snapshot,
            histories: histories,
            now: now,
            range: range
        )
    }

    var body: some View {
        if !demoMode.isOn {
            liveButton
        }
    }

    @ViewBuilder
    private var liveButton: some View {
        if let snapshot = Self.shareSnapshot(snapshot: repository.snapshot, costs: costs, now: .now, range: preferences.range) {
            ShareLink(
                item: ShareImage(snapshot: snapshot, colorScheme: colorScheme),
                preview: SharePreview(snapshot.previewTitle, image: Image(systemName: "chart.bar.fill"))
            ) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
        } else {
            Button {} label: {
                Label("Share", systemImage: "square.and.arrow.up")
            }
            .disabled(true)
        }
    }
}
