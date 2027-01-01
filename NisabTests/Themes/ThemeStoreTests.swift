import Foundation
import NisabCore
import SwiftUI
import Testing
@testable import Nisab

@MainActor @Suite(.serialized, .endsAHang)
struct ThemeStoreTests {
    private let defaults: UserDefaults
    private let paper: Theme

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "ThemeStoreTests-\(UUID())"))
        paper = try #require(ThemeFixtures.named("paper"))
    }

    private func store() -> ThemeStore { ThemeStore(defaults: defaults, themes: ThemeFixtures.shown) }

    private func connected(_ rig: FollowRig, reloads: Count = Count()) -> (ThemeStore, DemoMode) {
        let themes = store(), mode = rig.mode()
        ThemeWiring(themes: themes, demoMode: mode, client: rig.client) { reloads.value += 1 }.connect()
        return (themes, mode)
    }

    private final class Count { var value = 0 }

    private func waitUntil(_ condition: () -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(4)
        while !condition(), ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(20)) }
    }

    @Test func whoNeverChoseHasClassicAndNothingSaved() {
        #expect(store().theme == .classic)
        store().apply(.classic)
        #expect(defaults.object(forKey: SavedTheme.key) == nil)
        #expect(SavedTheme.load(from: defaults) == .classic)
    }

    @Test func theChoiceIsSavedAndClassicClearsIt() {
        store().apply(paper)
        #expect(defaults.string(forKey: SavedTheme.key) == paper.id.rawValue)
        #expect(store().theme == paper)
        store().apply(.classic)
        #expect(defaults.object(forKey: SavedTheme.key) == nil)
    }

    @Test func aThemeThisBuildDoesNotHaveShowsClassicAndIsKept() {
        defaults.set("future-theme", forKey: SavedTheme.key)
        #expect(store().theme == .classic)
        #expect(defaults.string(forKey: SavedTheme.key) == "future-theme")
    }

    @Test func aChangeReloadsTheWidgetsOnce() throws {
        let reloads = Count()
        let (themes, _) = connected(try FollowRig(), reloads: reloads)
        themes.apply(.classic)
        #expect(reloads.value == 0)
        themes.apply(paper)
        themes.apply(paper)
        #expect(reloads.value == 1)
    }

    @Test func aChangeReachesTheRunningActivitiesAndTheReturns() async throws {
        let rig = try FollowRig()
        let (themes, mode) = connected(rig)
        try rig.publish(["claude": 20])
        #expect(await mode.startFollowing(FollowChoice(["claude"])) == .started)
        mode.start()
        #expect(await mode.startFollowing(FollowChoice(["codex"])) == .started)
        #expect(rig.client.running.allSatisfy { $0.state.theme == nil })
        let before = rig.client.running.map(\.state)

        themes.apply(paper)
        try await waitUntil { rig.client.updates.count == 2 && rig.client.returnThemes.count == 1 }

        #expect(rig.client.running.map(\.state.theme) == ["paper", "paper"])
        #expect(rig.client.running.map(\.state.rows) == before.map(\.rows))
        #expect(rig.client.returnThemes == ["paper"])

        themes.apply(.classic)
        try await waitUntil { rig.client.updates.count == 4 }
        #expect(rig.client.running.map(\.state) == before)
        #expect(rig.client.started.count == 2)
    }

    @Test func aNewReadingKeepsTheTheme() async throws {
        let rig = try FollowRig()
        defaults.set(paper.id.rawValue, forKey: SavedTheme.key)
        _ = connected(rig)
        try rig.publish(["claude": 20, "codex": 30])
        #expect(await rig.start("claude", "codex") == .started)
        #expect(rig.client.running.first?.state.theme == "paper")
        rig.advance(600)
        try rig.publish(["claude": 25], failed: ["codex"])
        await rig.repository.refresh()
        #expect(rig.client.running.first?.state.used["claude"] == 25)
        #expect(rig.client.published.allSatisfy { $0.theme == "paper" })
    }

    @Test func heldRowsKeepTheLookAndTheTheme() {
        let look = FollowLook(shows: .week)
        let state = FollowState(rows: [FollowSamples.row()], preparedAt: FollowSamples.evening, look: look, theme: "paper")
        let added = state.adding([FollowSamples.row(provider: "codex")])
        #expect(added.rows.count == 2 && added.look == look && added.theme == "paper")
    }

    @Test func aReturnWithoutAThemeReadsAndWritesAsBefore() throws {
        let old = Data(#"{"isLate":false}"#.utf8)
        let state = try JSONDecoder().decode(ReturnAttributes.ContentState.self, from: old)
        #expect(state == ReturnAttributes.ContentState(isLate: false))
        #expect(try JSONEncoder().encode(state) == old)
        #expect(try JSONDecoder().decode(BuildBeforeThemes.self, from: JSONEncoder().encode(ReturnAttributes.ContentState(isLate: true, theme: "paper"))).isLate)
    }

    private struct BuildBeforeThemes: Decodable { let isLate: Bool }
}
