import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor @Suite(.serialized, .endsAHang)
struct FollowUpgradeTests {
    nonisolated private static let hour: TimeInterval = 3_600

    private let rig: ReturnRig

    private var client: FakeActivityClient { rig.rig.client }
    private var follow: FollowController { rig.rig.follow }

    init() async throws {
        rig = try ReturnRig()
        try await rig.follow("claude", "codex", usages: ["claude": .init(week: 40), "codex": .init(week: 55)])
    }

    private func updateFromBuild17(age: TimeInterval) throws {
        let card = try #require(client.running.first)
        let rows = card.state.rows.map {
            FollowRow(provider: $0.provider, usedPercent: $0.usedPercent, resetsAt: $0.resetsAt, isSession: $0.isSession, observedAt: $0.observedAt)
        }
        client.dismissAll()
        client.seed(RunningFollow(
            id: "build-17", isSample: false, startedAt: card.startedAt, state: FollowState(rows: rows, preparedAt: card.state.preparedAt), hasEnded: false
        ))
        rig.rig.advance(age)
        if age >= FollowListing.lifetime { client.endAll() }
        rig.relaunch()
    }

    private func weeks(_ state: FollowState?) throws -> [String?] {
        let state = try #require(state)
        return FollowModel(state, isStale: false, locale: FollowSamples.english).rows.map { $0.week?.percent }
    }

    @Test(arguments: [1.5 * hour, 9 * hour])
    func openingAfterTheUpdateRenewsWithBothLimits(_ age: TimeInterval) async throws {
        try updateFromBuild17(age: age)
        #expect(try weeks(await client.follows().first?.state) == [nil, nil])
        let added = rig.center.added.count

        await rig.mode.appBecameActive()

        #expect(client.running.count == 1)
        #expect(client.removed == ["build-17"])
        #expect(client.running.first?.startedAt == rig.rig.now)
        #expect(client.running.first?.state.providers == ["claude", "codex"])
        #expect(try weeks(client.running.first?.state) == ["40%", "55%"])
        #expect(rig.center.added.count == added)
        #expect(client.scheduled.count == 2)
    }

    @Test func aCardUnderAnHourOldGainsTheWeekFromTheSameReading() async throws {
        try updateFromBuild17(age: 600)
        await rig.mode.renewFollowing()
        #expect(try weeks(client.running.first?.state) == [nil, nil])

        await rig.rig.repository.refresh()

        #expect(client.running.map(\.id) == ["build-17"])
        #expect(client.removed.isEmpty)
        #expect(try weeks(client.running.first?.state) == ["40%", "55%"])
    }

    @Test func aProviderWithoutAReadingKeepsItsOldRow() async throws {
        try await rig.read(["claude": .init(week: 41)], failed: ["codex"])
        try updateFromBuild17(age: 2 * Self.hour)

        await rig.mode.renewFollowing()

        #expect(client.running.map(\.id) == ["new-2"])
        #expect(client.running.first?.state.providers == ["claude", "codex"])
        #expect(try weeks(client.running.first?.state) == ["41%", nil])
    }

    @Test func aTimeLimitFoundInTheBackgroundAfterTheUpdateRenewsWithBothLimits() async throws {
        try updateFromBuild17(age: 9 * Self.hour)
        rig.rig.place.isInBackground = true
        await rig.mode.resumeFollowing()
        #expect(client.removed == ["build-17"])
        #expect(client.running.isEmpty)

        rig.rig.place.isInBackground = false
        await rig.mode.appBecameActive()

        #expect(client.running.count == 1)
        #expect(try weeks(client.running.first?.state) == ["40%", "55%"])
    }

    @Test func stopOnTheOldCardIsFinal() async throws {
        try updateFromBuild17(age: 2 * Self.hour)
        await rig.mode.stopFollowing(isSample: false)
        await rig.mode.appBecameActive()
        #expect(client.started.count == 1)
        #expect(client.running.isEmpty)
        #expect(rig.center.pending.isEmpty)
    }

    @Test func stopWhileTheOldCardIsRenewedLeavesNoCard() async throws {
        try updateFromBuild17(age: 2 * Self.hour)
        let gate = Gate()
        client.holdNextStart(at: gate)
        let opening = Task { await rig.mode.appBecameActive() }
        await gate.waitUntilReached()
        let stop = Task { await rig.mode.stopFollowing(isSample: false) }
        while follow.status != .off { await Task.yield() }
        await gate.open()
        await opening.value
        await stop.value
        #expect(client.running.isEmpty)
        #expect(rig.center.pending.isEmpty)
        #expect(rig.rig.defaults.object(forKey: FollowStorage.choiceKey) == nil)
    }
}
