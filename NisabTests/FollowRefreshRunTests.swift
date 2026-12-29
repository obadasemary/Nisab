import CloudKit
import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor @Suite(.endsAHang)
struct FollowRefreshRunTests {
    private let rig: RefreshRig

    init() throws {
        rig = try RefreshRig()
    }

    @Test func aRunUpdatesTheActivityAndSchedulesTheNextOne() async throws {
        await rig.start()
        rig.base.advance(1_800)
        try rig.base.publish(["claude": 62, "cursor": 91])

        #expect(await rig.scheduler.launch().result() == true)

        #expect(rig.base.client.updates.map(\.used) == [["claude": 62, "cursor": 91]])
        #expect(rig.refreshes.count == 1)
        #expect(rig.scheduler.pending == rig.base.now + FollowRefresh.interval)
        #expect(rig.scheduler.submissions.count == 2)
    }

    @Test func theAppCanStartForARun() async throws {
        await rig.start()
        rig.base.advance(1_800)
        try rig.base.publish(["claude": 62, "cursor": 91])
        rig.relaunch()

        #expect(await rig.scheduler.launch().result() == true)

        #expect(rig.base.client.updates.map(\.used) == [["claude": 62, "cursor": 91]])
        #expect(rig.base.client.started.count == 1)
        #expect(rig.scheduler.pending == rig.base.now + FollowRefresh.interval)
    }

    enum EndWhileClosed: CaseIterable { case endedBySystem, dismissed, choiceCleared }

    @Test(arguments: EndWhileClosed.allCases)
    func aRunAfterFollowingEndedDoesNothing(_ ending: EndWhileClosed) async {
        await rig.start()
        switch ending {
        case .endedBySystem: rig.base.client.endAll()
        case .dismissed: rig.base.client.dismissAll()
        case .choiceCleared:
            rig.base.client.dismissAll()
            StopFollowingIntent.clearChoice(isSample: false, in: rig.base.defaults)
        }
        rig.base.advance(1_800)
        rig.relaunch()
        let fetches = rig.base.cloud.fetchCount

        #expect(await rig.scheduler.launch().result() == true)

        #expect(rig.base.cloud.fetchCount == fetches)
        #expect(rig.refreshes.count == 0)
        #expect(rig.base.client.updates.isEmpty)
        #expect(rig.scheduler.submissions.count == 1)
        #expect(rig.scheduler.pending == nil)
        #expect(rig.lines.count == 1)
        #expect(rig.lines.first?.contains("activity none") == true)
    }

    @Test func aFailedFetchLeavesTheActivityAloneAndSchedulesTheNextOne() async {
        await rig.start()
        rig.base.advance(1_800)
        rig.base.cloud.failFetches(with: CKError(.networkUnavailable))

        #expect(await rig.scheduler.launch().result() == false)

        #expect(rig.base.client.updates.isEmpty)
        #expect(rig.base.client.removed.isEmpty)
        #expect(rig.base.client.running.map(\.state.used) == [["claude": 20, "cursor": 90]])
        #expect(rig.scheduler.pending == rig.base.now + FollowRefresh.interval)
    }

    @Test func expiryDuringAFetchThatNeverAnswersCompletesOnceAndSchedulesTheNextOne() async {
        await rig.start()
        rig.base.advance(1_800)
        rig.base.cloud.holdFetches()
        let fetches = rig.base.cloud.fetchCount
        let task = rig.scheduler.launch()
        await rig.waitForTheFetch(after: fetches)
        #expect(task.results.isEmpty)

        task.expire()

        #expect(task.results == [false])
        #expect(rig.scheduler.pending == rig.base.now + FollowRefresh.interval)
        #expect(rig.scheduler.submissions.count == 2)
        #expect(rig.lines.count == 1)
        task.expire()
        rig.base.cloud.releaseFetches()
        await eventually { rig.base.repository.lastFetchAt == rig.base.now }
        for _ in 0..<100 { await Task.yield() }
        #expect(task.results == [false])
        #expect(rig.scheduler.submissions.count == 2)
        #expect(rig.lines.count == 1)
    }

    @Test func expiryCancelsTheWork() async {
        await rig.start()
        let wasCancelled = CallCounter()
        rig.refresh?.work = {
            try? await Task.sleep(for: .never)
            if Task.isCancelled { wasCancelled.count += 1 }
        }
        let task = rig.scheduler.launch()
        await eventually { rig.scheduler.submissions.count == 2 }

        task.expire()

        await eventually { wasCancelled.count == 1 }
        #expect(wasCancelled.count == 1)
        #expect(task.results == [false])
    }

    @Test func expiryBeforeTheFirstCheckStillSchedulesTheNextOne() async {
        await rig.start()
        rig.base.advance(1_800)
        let task = rig.scheduler.launch()

        task.expire()

        #expect(task.results == [false])
        #expect(rig.scheduler.pending == rig.base.now + FollowRefresh.interval)
        for _ in 0..<100 { await Task.yield() }
        #expect(rig.refreshes.count == 0)
        #expect(rig.scheduler.submissions.count == 2)
    }

    @Test func expiryBeforeTheFirstCheckLeavesNothingScheduledWhenFollowingEnded() async {
        await rig.start()
        rig.base.client.endAll()
        rig.base.advance(1_800)
        rig.relaunch()
        let task = rig.scheduler.launch()

        task.expire()
        await eventually { rig.base.follow.status == .stoppedBySystem }
        await eventually(within: .seconds(1)) { rig.scheduler.pending == nil }

        #expect(task.results == [false])
        #expect(rig.scheduler.pending == nil)
        #expect(rig.refreshes.count == 0)
    }

    @Test func stopDuringARunLeavesNothingScheduled() async throws {
        await rig.start()
        rig.base.advance(1_800)
        try rig.base.publish(["claude": 62, "cursor": 91])
        rig.base.cloud.holdFetches()
        let fetches = rig.base.cloud.fetchCount
        let task = rig.scheduler.launch()
        await rig.waitForTheFetch(after: fetches)

        await rig.base.follow.stop()
        rig.base.cloud.releaseFetches()

        #expect(await task.result() == true)
        #expect(rig.base.client.updates.isEmpty)
        #expect(rig.base.client.running.isEmpty)
        #expect(rig.scheduler.pending == nil)
    }

    @Test func expiryAfterStopSchedulesNothing() async {
        await rig.start()
        rig.base.cloud.holdFetches()
        let fetches = rig.base.cloud.fetchCount
        let task = rig.scheduler.launch()
        await rig.waitForTheFetch(after: fetches)
        await rig.base.follow.stop()

        task.expire()

        #expect(task.results.count == 1)
        #expect(rig.scheduler.pending == nil)
        rig.base.cloud.releaseFetches()
    }

    @Test func anotherAccountFoundDuringARunLeavesNothingScheduled() async throws {
        await rig.start()
        rig.base.advance(1_800)
        rig.base.account.signIn("B")
        rig.relaunch()

        _ = await rig.scheduler.launch().result()

        #expect(rig.base.client.running.isEmpty)
        #expect(rig.scheduler.pending == nil)
    }

    @Test func aRunWhoseNextRequestIsRefusedStillUpdates() async throws {
        await rig.start()
        rig.base.advance(1_800)
        try rig.base.publish(["claude": 62, "cursor": 91])
        rig.scheduler.refuses = true

        #expect(await rig.scheduler.launch().result() == true)

        #expect(rig.base.client.updates.map(\.used) == [["claude": 62, "cursor": 91]])
    }

    @Test func theDisabledFeatureOnlyAnswersATaskThatIsLeft() async {
        await rig.start()
        rig.relaunch(isEnabled: false)
        await rig.base.follow.resume()
        #expect(await rig.base.start("claude") == .failed)
        let fetches = rig.base.cloud.fetchCount

        let task = rig.scheduler.launch()

        #expect(task.results == [true])
        for _ in 0..<100 { await Task.yield() }
        #expect(rig.base.cloud.fetchCount == fetches)
        #expect(rig.scheduler.submissions.count == 1)
        #expect(rig.scheduler.pending == nil)
        #expect(rig.lines.isEmpty)
    }

    @Test func eachRunLogsOneLineWithThePlannedTime() async throws {
        await rig.start()
        let planned = rig.base.now + FollowRefresh.interval
        rig.base.advance(1_800)
        rig.relaunch()
        await rig.base.follow.resume()

        _ = await rig.scheduler.launch().result()

        let style = Date.ISO8601FormatStyle.iso8601
        #expect(rig.lines == [
            "background refresh: planned \(planned.formatted(style)), started \(rig.base.now.formatted(style)), activity unchanged, took 0.0 s"
        ])
    }

    @Test func theLineSaysWhenTheTimeRanOut() {
        let line = FollowRefresh.line(planned: nil, started: FollowRig.start, ended: FollowRig.start + 29.84, result: .updated, hasExpired: true)
        #expect(line.hasPrefix("background refresh: planned unknown, started "))
        #expect(line.hasSuffix(", activity updated, took 29.8 s, out of time"))
    }
}
