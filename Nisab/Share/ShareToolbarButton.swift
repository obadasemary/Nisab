import NisabCore
import SwiftUI

struct ShareToolbarButton: View {
    @Environment(DemoMode.self) private var demoMode
    @Environment(CostPreferences.self) private var preferences
    @Environment(\.themeStyle) private var style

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

    @MainActor
    static func shareImage(session: AppSession, date: Date, range: CostRange, colorScheme: ColorScheme) -> ShareImage? {
        shareSnapshot(snapshot: session.repository.snapshot, costs: session.costs, now: session.sampleDate ?? date, range: range)
            .map { ShareImage(snapshot: $0, colorScheme: colorScheme, isSample: session.sampleDate != nil) }
    }

    var body: some View {
        button.tint(style.hasSystemMarks ? nil : style.primaryColor)
    }

    @ViewBuilder
    private var button: some View {
        if let image = Self.shareImage(session: demoMode.activeSession, date: .now, range: preferences.range, colorScheme: colorScheme) {
            ShareLink(
                item: image,
                preview: SharePreview(image.previewTitle, image: Image(systemName: "chart.bar.fill"))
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
