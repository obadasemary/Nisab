import Foundation
import NisabCore
import SwiftUI
import Testing
import WidgetKit
@testable import Nisab

@Suite @MainActor
struct WidgetImageTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["NISAB_WIDGET_SAMPLE_DIR"] != nil))
    func writesSamplesWhenAsked() throws {
        let path = try #require(ProcessInfo.processInfo.environment["NISAB_WIDGET_SAMPLE_DIR"])
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for family in Family.all {
            let samples = try samples(for: family)
            let pageLength = 5
            let pages = family.kind == .systemExtraLarge ? stride(from: 0, to: samples.count, by: pageLength).map { Array(samples[$0...].prefix(pageLength)) } : [samples]
            for (index, page) in pages.enumerated() {
                let name = pages.count == 1 ? family.name : "\(family.name)-\(index + 1)"
                try render(page, family: family, colorScheme: .light, to: directory.appending(path: "\(name)-light.png"))
                try render(page, family: family, colorScheme: .dark, to: directory.appending(path: "\(name)-dark.png"))
            }
        }
    }

    private var theme: Theme {
        ProcessInfo.processInfo.environment["NISAB_SURFACE_THEME"].flatMap(ThemeFixtures.named) ?? .classic
    }

    private func render(_ samples: [WidgetSample], family: Family, colorScheme: ColorScheme, to file: URL) throws {
        let canvas = VStack(alignment: .leading, spacing: 16) {
            ForEach(Array(samples.enumerated()), id: \.offset) { _, sample in
                VStack(alignment: .leading, spacing: 6) {
                    Text(sample.title).font(.caption)
                    WidgetFace(entry: sample.entry, family: family.kind)
                        .redacted(reason: sample.isHidden ? .privacy : [])
                        .frame(width: family.width, height: family.height)
                        .background { if !family.isAccessory { WidgetPage() } }
                        .clipShape(.rect(cornerRadius: family.isAccessory ? 0 : 28))
                        .widgetTheme(theme, isAccessory: family.isAccessory)
                        .displayEnvironment()
                }
            }
        }
        .padding(16)
        .background(Color(uiColor: .systemBackground))
        .environment(\.colorScheme, colorScheme)
        let renderer = ImageRenderer(content: canvas)
        renderer.scale = family.kind == .systemLarge || family.kind == .systemExtraLarge ? 2 : 3
        let data = try #require(renderer.uiImage?.pngData())
        try data.write(to: file)
    }

    private func samples(for family: Family) throws -> [WidgetSample] {
        if family.kind == .systemExtraLarge { return try ExtraLargeWidgetSamples.all() }
        let date = WidgetTestData.now
        let sample = try #require(WidgetSamples.snapshot(at: date))
        let old = try #require(WidgetSamples.snapshot(at: date.addingTimeInterval(-86_400)))
        let maximum = try #require(WidgetSamples.snapshot(at: date, usedPercent: 100))
        let failed = try WidgetTestData.snapshot()
        if family.kind == .systemLarge {
            return [
                WidgetSample(title: "One provider", entry: entry(sample, family: family, selected: ["codex"])),
                WidgetSample(title: "Three providers", entry: entry(sample, family: family, selected: ["codex", "claude", "cursor"])),
                WidgetSample(title: "Four providers", entry: entry(sample, family: family, selected: ["codex", "claude", "cursor", "gemini"])),
                WidgetSample(title: "Six providers", entry: entry(sample, family: family)),
                WidgetSample(title: "Old reading", entry: entry(old, family: family)),
                WidgetSample(title: "No data", entry: entry(nil, family: family)),
                WidgetSample(title: "Unavailable", entry: entry(sample, family: family, selected: ["codex", "claude", "amp", "gemini"]))
            ]
        }
        return [
            WidgetSample(title: "Normal", entry: entry(sample, family: family)),
            WidgetSample(title: "Old reading", entry: entry(old, family: family)),
            WidgetSample(title: "No data", entry: entry(nil, family: family)),
            WidgetSample(title: "Unavailable", entry: entry(failed, family: family, selected: family.isAccessory ? ["gemini"] : ["gemini", "codex", "claude"])),
            WidgetSample(title: "100% used, long countdown", entry: entry(maximum, family: family)),
            WidgetSample(title: "No usage", entry: entry(try snapshot(usage: "{}"), family: family)),
            WidgetSample(title: "Old reading, 100% used", entry: entry(try snapshot(usage: #"{"primary":{"usedPercent":100}}"#, at: date.addingTimeInterval(-86_400)), family: family))
        ]
    }

    private func snapshot(usage: String, at date: Date = WidgetTestData.now) throws -> UsageSnapshot {
        try UsageSnapshot(generatedAt: date, cliVersion: "test", macName: "Example", usageJSON: Data(#"[{"provider":"claude","usage":\#(usage)}]"#.utf8))
    }

    private func entry(_ snapshot: UsageSnapshot?, family: Family, selected: [String] = []) -> WidgetReadingEntry {
        let date = WidgetTestData.now
        return WidgetReadingEntry(
            date: date,
            content: WidgetContent(snapshot: snapshot, providerIdentifiers: selected, maximumProviderCount: family.kind.providerCount(for: selected), now: date)
        )
    }

    private struct Family {
        let kind: WidgetFamily
        let name: String
        let width: CGFloat
        let height: CGFloat

        var isAccessory: Bool { kind == .accessoryCircular || kind == .accessoryRectangular }

        static let all: [Self] = [
            Self(kind: .systemSmall, name: "small", width: 170, height: 170),
            Self(kind: .systemMedium, name: "medium", width: 364, height: 170),
            Self(kind: .systemLarge, name: "large", width: 364, height: 382),
            Self(kind: .systemExtraLarge, name: "extra-large", width: 716, height: 345),
            Self(kind: .systemExtraLarge, name: "extra-large-mini", width: 634.5, height: 305.5),
            Self(kind: .accessoryCircular, name: "circular", width: 76, height: 76),
            Self(kind: .accessoryRectangular, name: "rectangular", width: 172, height: 76)
        ]
    }
}
