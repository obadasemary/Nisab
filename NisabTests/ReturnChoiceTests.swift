import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor @Suite(.serialized, .endsAHang)
struct ReturnChoiceTests {
    private typealias Usage = ReturnRig.Usage
    private typealias Announce = FollowSettings.Announce

    enum Availability: CaseIterable, Sendable { case allowed, refused, off }

    struct Case: Sendable, CustomStringConvertible {
        let announce: FollowSettings.Announce
        var next: FollowSettings.Announce?
        let availability: Availability
        let isActive: Bool
        var description: String { "\(announce)\(next.map { " to \($0)" } ?? ""), \(availability), \(isActive ? "foreground" : "background")" }
    }

    private nonisolated static let cases = Announce.allCases.flatMap { announce in
        Availability.allCases.flatMap { availability in
            [true, false].map { Case(announce: announce, availability: availability, isActive: $0) }
        }
    }

    private nonisolated static let changes = Announce.allCases.flatMap { announce in
        Announce.allCases.filter { $0 != announce }.flatMap { next in
            Availability.allCases.flatMap { availability in
                [true, false].map { Case(announce: announce, next: next, availability: availability, isActive: $0) }
            }
        }
    }

    private static func following(
        _ settings: FollowSettings, _ usages: [String: Usage] = ["claude": Usage()], isActive: Bool = true
    ) async throws -> ReturnRig {
        let rig = try ReturnRig()
        rig.isActive = isActive
        await rig.rig.follow.change(settings).value
        try rig.publish(usages)
        await rig.rig.repository.refresh()
        await rig.reconcile()
        #expect(await rig.mode.startFollowing(FollowChoice(usages.keys.sorted())) == .started)
        return rig
    }

    private static func set(_ availability: Availability, on rig: ReturnRig) {
        switch availability {
        case .allowed: break
        case .refused: rig.rig.client.refuseReturns("claude")
        case .off: rig.rig.client.allow(false)
        }
    }

    private static func expectOneAnnouncement(_ rig: ReturnRig, isCovered: Bool, _ comment: Comment? = nil) async {
        #expect(rig.sounds() == (isCovered ? 1 : 0), comment)
        #expect(rig.saved.pending.map(\.item) == (isCovered ? [ReturnRig.item()] : []), comment)
        #expect(await rig.reminderResets() == (isCovered ? [] : [ReturnRig.reset]), comment)
        rig.rig.advance(7_260)
        #expect(rig.macAlertHasSound() == !isCovered, comment)
    }

    @Test(arguments: cases)
    func everyChoiceAnnouncesOnce(_ sample: Case) async throws {
        let rig = try await Self.following(FollowSettings(announce: sample.announce), isActive: false)
        Self.set(sample.availability, on: rig)
        rig.isActive = sample.isActive
        await rig.returns?.plan()

        let hasActivity = sample.announce != .notification && sample.availability == .allowed && sample.isActive
        #expect(rig.rig.client.returns.map(\.hasSound) == (hasActivity ? [sample.announce == .liveActivity] : []))
        #expect(rig.center.requests.map(\.hasSound) == (sample.announce == .liveActivity ? [] : [true]))
        await Self.expectOneAnnouncement(rig, isCovered: sample.announce != .liveActivity || hasActivity)
    }

    @Test(arguments: changes)
    func changingAnnounceReschedulesAtOnce(_ sample: Case) async throws {
        let next = try #require(sample.next)
        let rig = try await Self.following(FollowSettings(announce: sample.announce))
        Self.set(sample.availability, on: rig)
        rig.isActive = sample.isActive
        await rig.rig.follow.change(FollowSettings(announce: next)).value

        #expect(rig.center.requests.isEmpty == (next == .liveActivity))
        if next == .notification { #expect(rig.rig.client.returns.isEmpty) }
        let canPlan = sample.availability == .allowed && sample.isActive
        if canPlan { #expect(rig.rig.client.returns.count == (next == .notification ? 0 : 1)) }
        await Self.expectOneAnnouncement(rig, isCovered: next != .liveActivity || canPlan)
    }

    @Test func liveActivityOnlyAddsNoReturnNotification() async throws {
        let rig = try await Self.following(FollowSettings(announce: .liveActivity))
        #expect(rig.center.added.isEmpty)
        #expect(rig.rig.client.returns.map(\.hasSound) == [true])
        for isActive in [true, false] {
            rig.isActive = isActive
            await rig.returns?.plan()
        }
        #expect(rig.rig.client.scheduled.count == 1)
        #expect(rig.center.added.isEmpty)
        await Self.expectOneAnnouncement(rig, isCovered: true)
    }

    @Test func liveActivityOnlyInTheBackgroundKeepsTheNormalAlerts() async throws {
        let rig = try await Self.following(FollowSettings(announce: .liveActivity), isActive: false)
        #expect(rig.center.added.isEmpty)
        #expect(rig.saved == AnnouncedReturns())
        await Self.expectOneAnnouncement(rig, isCovered: false)
    }

    @Test func liveActivityOnlyInTheBackgroundAddsTheReminderOnceTheLevelIsReached() async throws {
        let rig = try await Self.following(FollowSettings(announce: .liveActivity), ["claude": Usage(used: 40)], isActive: false)
        #expect(await rig.reminderResets().isEmpty)

        try await rig.read(["claude": Usage()])

        #expect(await rig.reminderResets() == [ReturnRig.reset])
        #expect(rig.saved.covered.isEmpty)
    }

    @Test func liveActivityOnlyIsRememberedByAnAppStartedInTheBackground() async throws {
        let rig = try await Self.following(FollowSettings(announce: .liveActivity), ["claude": Usage(used: 40)])
        rig.relaunch()
        rig.isActive = false
        await rig.mode.resumeFollowing()
        try await rig.read(["claude": Usage()])
        #expect(rig.center.added.isEmpty)
        #expect(rig.saved.pending.isEmpty)
    }

    @Test(arguments: [false, true])
    func aLostActivityGivesTheNormalAlertsBack(_ isOff: Bool) async throws {
        let rig = try await Self.following(FollowSettings(announce: .liveActivity))
        if isOff { rig.rig.client.allow(false) } else { rig.rig.client.dismissReturns() }
        rig.isActive = false
        await rig.returns?.plan()
        #expect(rig.rig.client.returns.isEmpty)
        #expect(rig.center.added.isEmpty)
        await Self.expectOneAnnouncement(rig, isCovered: false)
    }

    @Test(arguments: [false, true])
    func aLostActivityIsPlannedAgainWhenNisabOpens(_ isOff: Bool) async throws {
        let rig = try await Self.following(FollowSettings(announce: .liveActivity))
        if isOff { rig.rig.client.allow(false) } else { rig.rig.client.dismissReturns() }
        rig.isActive = false
        await rig.returns?.plan()
        #expect(rig.saved.cancelled.map(\.item) == [ReturnRig.item()])
        #expect(await rig.reminderResets() == [ReturnRig.reset])

        rig.rig.client.allow(true)
        rig.isActive = true
        await rig.returns?.plan()
        #expect(rig.rig.client.returns.map(\.hasSound) == [true])
        #expect(rig.center.added.isEmpty)
        await Self.expectOneAnnouncement(rig, isCovered: true)
    }

    @Test func aResetThatMovesInTheBackgroundGivesTheNormalAlertsBack() async throws {
        let rig = try await Self.following(FollowSettings(announce: .liveActivity))
        rig.isActive = false
        try await rig.read(["claude": Usage(resetsIn: 7_230)])
        #expect(rig.sounds() == 1)
        #expect(rig.saved.pending.count == 1)

        try await rig.read(["claude": Usage(resetsIn: 8_400)])
        #expect(rig.rig.client.returns.isEmpty)
        #expect(rig.saved.pending.isEmpty)
        #expect(await rig.reminderResets() == [ReturnRig.start + 8_400])

        rig.isActive = true
        await rig.returns?.plan()
        #expect(rig.rig.client.returns.map(\.item) == [ReturnRig.item(at: ReturnRig.start + 8_400)])
        #expect(await rig.reminderResets().isEmpty)
        #expect(rig.center.added.isEmpty)
    }

    @Test(arguments: [Announce.both, .liveActivity])
    func nothingIsLostWhileTheNewActivityIsScheduled(_ announce: FollowSettings.Announce) async throws {
        let rig = try await Self.following(FollowSettings(announce: announce))
        let gate = Gate()
        rig.rig.client.holdNextSchedule(at: gate)
        let change: Task<Void, Never>
        if announce == .both {
            change = rig.rig.follow.change(FollowSettings(announce: .liveActivity))
        } else {
            rig.rig.advance(300)
            try rig.publish(["claude": Usage(resetsIn: 8_400)])
            change = Task { await rig.rig.repository.refresh() }
        }
        await gate.waitUntilReached()
        #expect(rig.center.requests.map(\.hasSound) == (announce == .both ? [true] : []))
        #expect(rig.saved.pending.isEmpty == (announce == .liveActivity))
        await gate.open()
        await change.value
        #expect(rig.sounds() == 1)
        #expect(rig.center.requests.isEmpty)
    }

    @Test func anEarlierReturnTakesThePlaceAndTheLaterOneGetsItsNormalAlerts() async throws {
        let later = ["claude": Usage(), "zai": Usage(used: 40, resetsIn: 6_000)]
        let rig = try await Self.following(FollowSettings(announce: .liveActivity), later)
        rig.rig.client.limitReturns(to: 1)
        #expect(rig.rig.client.returns.map(\.item.provider) == ["claude"])

        try await rig.read(later.merging(["zai": Usage(resetsIn: 6_000)]) { $1 })
        #expect(rig.rig.client.returns.map(\.item.provider) == ["zai"])
        #expect(rig.saved.pending.map(\.item.provider) == ["zai"])
        #expect(await rig.reminders.pending.values.map(\.provider) == ["claude"])
        #expect(rig.center.added.isEmpty)
    }

    @Test func stopGivesTheNormalAlertsBack() async throws {
        let rig = try await Self.following(FollowSettings(announce: .liveActivity))
        await rig.mode.stopFollowing(isSample: false)
        #expect(rig.rig.client.returns.isEmpty)
        await Self.expectOneAnnouncement(rig, isCovered: false)
    }

    @Test func eightHourLimitKeepsTheActivity() async throws {
        let rig = try await Self.following(FollowSettings(announce: .liveActivity))
        rig.rig.client.endAll()
        await rig.mode.resumeFollowing()
        rig.rig.follow.dismissStopped()
        rig.relaunch()
        await rig.mode.resumeFollowing()
        #expect(rig.rig.client.scheduled.count == 1)
        #expect(rig.center.added.isEmpty)
        await Self.expectOneAnnouncement(rig, isCovered: true)
    }

    @Test func liveActivityOnlyNeedsNoNotificationPermission() async throws {
        let rig = try ReturnRig()
        rig.permission.set(.denied)
        await rig.rig.follow.change(FollowSettings(announce: .liveActivity, timing: .everyReset)).value
        try await rig.follow("claude", usages: ["claude": Usage(used: 40)])
        #expect(rig.rig.client.returns.map(\.hasSound) == [true])
        #expect(rig.saved.pending.count == 1)

        rig.rig.client.dismissReturns()
        rig.isActive = false
        await rig.returns?.plan()
        #expect(rig.center.added.isEmpty)
        #expect(rig.saved.pending.isEmpty)
    }

    @Test(arguments: Announce.allCases)
    func everyResetPlansBelowTheLevel(_ announce: FollowSettings.Announce) async throws {
        let rig = try await Self.following(FollowSettings(announce: announce), ["claude": Usage(used: 40)])
        #expect(rig.sounds() == 0)

        await rig.rig.follow.change(FollowSettings(announce: announce, timing: .everyReset)).value
        #expect(rig.sounds() == 1)
        #expect(rig.center.requests.isEmpty == (announce == .liveActivity))

        await rig.rig.follow.change(FollowSettings(announce: announce)).value
        #expect(rig.sounds() == 0)
        #expect(rig.rig.client.returns.isEmpty)
        #expect(rig.center.pending.isEmpty)
        #expect(await rig.reminderResets().isEmpty)
    }

    @Test(arguments: Availability.allCases, [true, false])
    func belowTheLevelTheNotificationReplacesAMissingActivity(_ availability: Availability, _ isActive: Bool) async throws {
        let settings = FollowSettings(announce: .liveActivity, timing: .everyReset)
        let rig = try await Self.following(settings, ["claude": Usage(used: 40)], isActive: false)
        Self.set(availability, on: rig)
        rig.isActive = isActive
        await rig.returns?.plan()
        let hasActivity = availability == .allowed && isActive
        #expect(rig.rig.client.returns.count == (hasActivity ? 1 : 0))
        #expect(rig.center.requests.map(\.hasSound) == (hasActivity ? [] : [true]))
        #expect(rig.sounds() == 1)
        let added = rig.center.added.count
        await rig.returns?.plan()
        #expect(rig.center.added.count == added)
    }

    @Test func pastTheLevelTheNormalAlertsReplaceThatNotification() async throws {
        let settings = FollowSettings(announce: .liveActivity, timing: .everyReset)
        let rig = try await Self.following(settings, ["claude": Usage(used: 40)], isActive: false)
        #expect(rig.center.pending == [ReturnRig.item()])
        try await rig.read(["claude": Usage()], after: 60)
        #expect(rig.center.pending.isEmpty)
        #expect(rig.saved.pending.isEmpty)
        #expect(await rig.reminderResets() == [ReturnRig.reset])
    }
}
