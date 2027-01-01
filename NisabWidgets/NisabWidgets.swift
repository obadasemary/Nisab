import AppIntents
import CloudKit
import NisabCore
import SwiftUI
import WidgetKit

struct LimitsWidgetConfiguration: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Usage Limits"
    static let description = IntentDescription("See session and weekly limits from your Mac.")

    @Parameter(
        title: "Providers",
        description: "Leave empty to pick providers automatically.",
        size: [
            .systemSmall: .init(min: 0, max: 1),
            .systemMedium: .init(min: 0, max: 3),
            .systemLarge: .init(min: 0, max: 6),
            .systemExtraLarge: .init(min: 0, max: 6),
            .accessoryCircular: .init(min: 0, max: 1),
            .accessoryRectangular: .init(min: 0, max: 1)
        ]
    )
    var providers: [WidgetProviderOption]?
}

struct LimitsTimelineProvider: AppIntentTimelineProvider {
    private let feed = WidgetFeed(store: WidgetData.file) {
        let store = CloudKitStore()
        return try await store.fetch(recordName: CloudRecords.Snapshot.recordName).map(CloudRecords.snapshot)
    }

    func placeholder(in context: Context) -> WidgetReadingEntry {
        sample(in: context)
    }

    func snapshot(for configuration: LimitsWidgetConfiguration, in context: Context) async -> WidgetReadingEntry {
        if context.isPreview { return sample(in: context) }
        return entry(snapshot: WidgetData.file?.load(), providers: configuration.providers?.map(\.id) ?? [], in: context, now: .now)
    }

    func timeline(for configuration: LimitsWidgetConfiguration, in context: Context) async -> Timeline<WidgetReadingEntry> {
        let result = await feed.timeline(
            providerIdentifiers: configuration.providers?.map(\.id) ?? [], maximumProviderCount: maximum(for: context),
            isDetailed: context.family.showsDetails
        )
        return Timeline(entries: result.entries, policy: .after(result.nextFetchDate))
    }

    private func sample(in context: Context) -> WidgetReadingEntry {
        let date = Date.now
        return entry(snapshot: WidgetSamples.snapshot(at: date), providers: [], in: context, now: date)
    }

    private func entry(snapshot: UsageSnapshot?, providers: [String], in context: Context, now: Date) -> WidgetReadingEntry {
        WidgetReadingEntry(
            date: now,
            content: WidgetContent(
                snapshot: snapshot, providerIdentifiers: providers, maximumProviderCount: maximum(for: context),
                isDetailed: context.family.showsDetails, now: now
            )
        )
    }

    private func maximum(for context: Context) -> Int {
        context.family.maximumProviderCount
    }
}

@main
struct NisabWidgetBundle: WidgetBundle {
    var body: some Widget {
        NisabWidgets()
        FollowActivityWidget()
        ReturnActivityWidget()
    }
}

struct NisabWidgets: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetData.kind, intent: LimitsWidgetConfiguration.self, provider: LimitsTimelineProvider()) { entry in
            LimitsWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Usage Limits")
        .description("See session and weekly limits from your Mac.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge, .accessoryCircular, .accessoryRectangular])
        .contentMarginsDisabled()
    }
}

private struct LimitsWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WidgetReadingEntry

    var body: some View {
        let theme = SavedTheme.load()
        WidgetFace(entry: entry, family: family)
            .containerBackground(for: .widget) {
                if family == .systemSmall || family == .systemMedium || family == .systemLarge || family == .systemExtraLarge {
                    WidgetPage().widgetTheme(theme, isAccessory: false)
                }
            }
            .widgetTheme(theme, isAccessory: family == .accessoryCircular || family == .accessoryRectangular)
            .displayEnvironment()
    }
}
