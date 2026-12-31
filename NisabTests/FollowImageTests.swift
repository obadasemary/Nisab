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

    private func samples(count: Int, now: Date) -> [FollowPicture] {
        let current = state(Array(repeating: .current, count: count), now: now)
        return [
            FollowPicture(title: "Current", state: current),
            FollowPicture(title: "Old", state: current, isStale: true),
            FollowPicture(title: "First one used up", state: state([.runOut] + Array(repeating: .current, count: count - 1), now: now)),
            FollowPicture(title: "Should be back", state: state([.shouldBeBack] + Array(repeating: .current, count: count - 1), now: now)),
            FollowPicture(title: "Mixed", state: state(Array([.weeklyUsedUp, .resetPassed, .runOut, .old, .shouldBeBack].prefix(count)), now: now))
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

    private func picture(_ samples: [FollowPicture], language: String, colorScheme: ColorScheme, size: DynamicTypeSize) throws -> Data {
        let page = VStack(alignment: .leading, spacing: 22) {
            ForEach(samples, id: \.title) { sample in
                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: sample.title).font(.system(size: 12))
                    HStack(alignment: .top, spacing: 16) {
                        sample.lockScreen
                        sample.expanded
                        VStack(alignment: .leading, spacing: 8) {
                            sample.island(isNarrow: false)
                            HStack(spacing: 8) {
                                sample.island(isNarrow: true)
                                sample.minimal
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
}
