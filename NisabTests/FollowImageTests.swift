import Foundation
import NisabCore
import SwiftUI
import Testing
@testable import Nisab

@Suite @MainActor
struct FollowImageTests {
    private nonisolated static let directory = ProcessInfo.processInfo.environment["NISAB_FOLLOW_SAMPLE_DIR"]
    private static let providers = ["claude", "codex", "cursor", "gemini", "antigravity"]
    private static let sizes: [(name: String, size: DynamicTypeSize)] = [("large", .large), ("xxxLarge", .xxxLarge), ("accessibility5", .accessibility5)]

    @Test(.enabled(if: directory != nil), arguments: FollowSamples.languages)
    func writesSamplesWhenAsked(_ language: String) throws {
        let directory = URL(fileURLWithPath: try #require(Self.directory), isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let now = Date.now
        for colorScheme in [ColorScheme.light, .dark] {
            for (name, size) in Self.sizes {
                for count in 1...5 {
                    let page = samples(count: count, now: now)
                    let data = try picture(page, language: language, colorScheme: colorScheme, size: size)
                    try data.write(to: directory.appending(path: "\(language)-\(count)-\(colorScheme == .dark ? "dark" : "light")-\(name).png"))
                }
            }
        }
    }

    private struct Sample {
        let title: String
        let state: FollowState
        var isStale = false
    }

    private func samples(count: Int, now: Date) -> [Sample] {
        let current = state(Array(repeating: .current, count: count), now: now)
        return [
            Sample(title: "Current", state: current),
            Sample(title: "Old", state: current, isStale: true),
            Sample(title: "First one used up", state: state([.runOut] + Array(repeating: .current, count: count - 1), now: now)),
            Sample(title: "Should be back", state: state([.shouldBeBack] + Array(repeating: .current, count: count - 1), now: now)),
            Sample(title: "Mixed", state: state(Array([.weeklyUsedUp, .resetPassed, .runOut, .old, .shouldBeBack].prefix(count)), now: now))
        ]
    }

    private func state(_ kinds: [FollowSamples.Kind], now: Date) -> FollowState {
        let used = [62.0, 35, 18, 44, 71]
        let rows = kinds.enumerated().map { index, kind in
            let provider = Self.providers[index]
            let isMonthly = provider == "cursor" && kind == .current
            return FollowSamples.row(
                isMonthly ? .days : kind, provider: provider, used: used[index], now: now, runsOutIn: kinds.count == 1 && kind == .current ? 4_000 : nil
            )
        }
        return FollowState(rows: rows, preparedAt: now)
    }

    private func picture(_ samples: [Sample], language: String, colorScheme: ColorScheme, size: DynamicTypeSize) throws -> Data {
        let page = VStack(alignment: .leading, spacing: 22) {
            ForEach(samples, id: \.title) { sample in
                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: sample.title).font(.system(size: 12))
                    HStack(alignment: .top, spacing: 16) {
                        lockScreen(sample)
                        expanded(sample)
                        VStack(alignment: .leading, spacing: 8) {
                            island(sample, isNarrow: false)
                            HStack(spacing: 8) {
                                island(sample, isNarrow: true)
                                minimal(sample)
                            }
                        }
                    }
                }
            }
        }
        .padding(20)
        .background(Color(uiColor: .systemGray4))
        .displayEnvironment(locale: FollowSamples.locale(language))
        .environment(\.colorScheme, colorScheme)
        .dynamicTypeSize(size)
        let renderer = ImageRenderer(content: page)
        renderer.scale = 2
        return try #require(renderer.uiImage?.pngData())
    }

    private func lockScreen(_ sample: Sample) -> some View {
        FollowLockScreenView(state: sample.state, isStale: sample.isStale, isSample: false)
            .frame(width: 371)
            .background(Color(uiColor: .secondarySystemBackground), in: .rect(cornerRadius: 24))
    }

    private func expanded(_ sample: Sample) -> some View {
        VStack(spacing: 0) {
            HStack {
                if FollowLockScreenView.isShort(providers: sample.state.rows.count) {
                    FollowReadingTime(state: sample.state, isStale: sample.isStale).padding(.leading, 6)
                    Spacer(minLength: 0)
                    FollowStopButton(isSample: false, isBesideSensor: true).padding(.trailing, 6)
                }
            }
            .frame(height: 36.67)
            FollowLockScreenView(state: sample.state, isStale: sample.isStale, isSample: false, place: .expanded)
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 13)
        .frame(width: 371)
        .background(.black, in: .rect(cornerRadius: 40))
        .environment(\.colorScheme, .dark)
    }

    private func island(_ sample: Sample, isNarrow: Bool) -> some View {
        IslandSides(
            spacing: isNarrow ? 40 : 124,
            leading: FollowCompactView(state: sample.state, isStale: sample.isStale, side: .leading, isNarrow: isNarrow),
            trailing: FollowCompactView(state: sample.state, isStale: sample.isStale, side: .trailing, isNarrow: isNarrow)
        )
        .padding(.horizontal, 7)
        .frame(height: 36.67)
        .background(.black, in: .capsule)
        .environment(\.colorScheme, .dark)
    }

    private func minimal(_ sample: Sample) -> some View {
        FollowCompactView(state: sample.state, isStale: sample.isStale, side: .minimal)
            .frame(width: 36.67, height: 36.67)
            .background(.black, in: .circle)
            .environment(\.colorScheme, .dark)
    }
}

private struct IslandSides: View {
    @Environment(\.layoutDirection) private var layoutDirection
    let spacing: CGFloat
    let leading: FollowCompactView
    let trailing: FollowCompactView

    var body: some View {
        HStack(spacing: spacing) {
            leading.environment(\.layoutDirection, layoutDirection)
            trailing.environment(\.layoutDirection, layoutDirection)
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}
