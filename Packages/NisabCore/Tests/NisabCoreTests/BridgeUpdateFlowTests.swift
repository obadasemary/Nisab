#if os(macOS)
import Foundation
@testable import NisabCore
import Testing

@MainActor
@Suite struct BridgeUpdateFlowTests {
    private let flow: BridgeUpdateFlow
    private let log = Log()

    @MainActor
    final class Log {
        var shown: [Bool] = []
        var hidden = 0
        var choices: [BridgeUpdateFlow.Choice] = []
        var cancelled = 0
        var acknowledged = 0
    }

    init() throws {
        let name = "BridgeUpdateFlowTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        flow = BridgeUpdateFlow(defaults: defaults)
        flow.show = { [log] in log.shown.append($0) }
        flow.hide = { [log] in log.hidden += 1 }
    }

    private func find(_ version: String, userInitiated: Bool = false) {
        flow.found(version, userInitiated: userInitiated) { [log] in log.choices.append($0) }
    }

    private func makeReady(_ version: String? = nil) {
        flow.ready(version) { [log] in log.choices.append($0) }
    }

    private func sparkleError(_ code: Int, underlying: NSError? = nil) -> NSError {
        NSError(domain: "SUSparkleErrorDomain", code: code, userInfo: underlying.map { [NSUnderlyingErrorKey: $0] } ?? [:])
    }

    @Test func dailyCheckAnnouncesAVersionOnceBehindOtherApps() {
        find("0.1.15")
        #expect(flow.step == .available(version: "0.1.15"))
        #expect(log.shown == [false])
        flow.choose(.later)
        #expect(flow.step == .idle)

        find("0.1.15")
        #expect(flow.step == .idle)
        #expect(log.shown == [false])
        #expect(log.choices == [.later, .later])
        #expect(flow.offeredVersion == "0.1.15")

        find("0.1.16")
        #expect(log.shown == [false, false])
    }

    @Test func askingAgainShowsAnAnnouncedVersionInFront() {
        find("0.1.15")
        flow.choose(.later)
        flow.check()
        find("0.1.15", userInitiated: true)
        #expect(flow.step == .available(version: "0.1.15"))
        #expect(log.shown == [false, true, true])
    }

    @Test func askingDuringADailyCheckShowsItsResult() {
        flow.check()
        find("0.1.15")
        #expect(flow.step == .available(version: "0.1.15"))
        #expect(log.shown == [true, true])
    }

    @Test func anUpdateToGetFromAPageIsAnnouncedOnce() throws {
        let page = try #require(URL(string: "https://example.com/release"))
        for _ in 0..<2 {
            flow.found("0.1.15", page: page, userInitiated: false) { [log] in log.choices.append($0) }
            if log.choices.isEmpty { #expect(flow.step == .availableOnPage(version: "0.1.15", page: page)) }
            flow.close()
        }
        #expect(log.shown == [false])
        #expect(log.choices == [.later, .later])
    }

    @Test func skippingRemovesTheOffer() {
        find("0.1.15")
        flow.choose(.skip)
        #expect(flow.offeredVersion == nil)
        #expect(log.choices == [.skip])
    }

    @Test func installRunsToTheEnd() {
        find("0.1.15")
        flow.choose(.install)
        flow.downloadStarted {}
        #expect(flow.step.downloadedFraction == nil)
        flow.downloadExpects(200)
        flow.downloadReceived(50)
        flow.downloadReceived(50)
        #expect(flow.step.downloadedFraction == 0.5)
        flow.downloadReceived(500)
        #expect(flow.step.downloadedFraction == 1)
        flow.prepare()
        #expect(!flow.canClose)
        makeReady()
        #expect(flow.step == .ready(version: "0.1.15"))
        #expect(log.choices == [.install])
        flow.choose(.install)
        #expect(flow.step == .finishingSync)
        flow.finishSync()
        flow.install()
        #expect(flow.step == .installing)
        #expect(log.choices == [.install, .install])
    }

    @Test func closingCancelsADownload() {
        flow.downloadStarted { [log] in log.cancelled += 1 }
        flow.close()
        flow.close()
        #expect(log.cancelled == 1)
        #expect(flow.step == .idle)
    }

    @Test func closingWhileInstallingDoesNotStopTheUpdate() {
        flow.prepare()
        flow.close()
        #expect(flow.step == .preparing)
        #expect(log.hidden == 0)
    }

    @Test func closingAnOfferMeansLater() {
        find("0.1.15")
        flow.close()
        #expect(log.choices == [.later])
        #expect(flow.offeredVersion == "0.1.15")
    }

    @Test func closingAResultAcknowledgesItOnce() {
        flow.finish(.upToDate) { [log] in log.acknowledged += 1 }
        flow.close()
        flow.close()
        #expect(log.acknowledged == 1)
    }

    @Test func beingUpToDateRemovesTheOffer() {
        find("0.1.15")
        flow.choose(.later)
        flow.finish(.upToDate)
        #expect(flow.offeredVersion == nil)
    }

    @Test(arguments: [4007, 4008])
    func refusingTheAdminPasswordIsNotAnError(_ code: Int) {
        flow.prepare()
        flow.fail(sparkleError(code)) { [log] in log.acknowledged += 1 }
        #expect(flow.step == .idle)
        #expect(log.acknowledged == 1)
    }

    @Test(arguments: [1003, 1005])
    func aDiskImageOrDownloadsCopyMustMoveFirst(_ code: Int) {
        flow.check()
        flow.fail(sparkleError(code))
        #expect(flow.step == .notInApplications)
    }

    @Test(arguments: [
        (3001, BridgeUpdateFlow.Failure.notVerified), (3002, .notVerified),
        (4001, .noPermission), (4012, .noPermission), (4005, .install),
    ])
    func namesTheFailure(code: Int, failure: BridgeUpdateFlow.Failure) {
        flow.prepare()
        flow.fail(sparkleError(code))
        guard case .failed(let shown, _) = flow.step else {
            Issue.record("Expected a failure")
            return
        }
        #expect(shown == failure)
    }

    @Test func losingTheNetworkDuringADownloadIsOffline() {
        flow.downloadStarted {}
        flow.fail(sparkleError(2001, underlying: NSError(domain: NSURLErrorDomain, code: NSURLErrorNetworkConnectionLost)))
        guard case .failed(.offline, let detail) = flow.step else {
            Issue.record("Expected offline")
            return
        }
        #expect(!detail.isEmpty)
    }

    @Test func aFailedDownloadDoesNotTakeTheFocus() {
        flow.downloadStarted {}
        flow.fail(sparkleError(2001))
        #expect(log.shown == [false])
    }

    @Test func tryingAgainKeepsTheWindowUntilTheNextCheck() {
        flow.check()
        flow.fail(sparkleError(2001)) { [log] in log.acknowledged += 1 }
        flow.retry()
        flow.dismissed()
        #expect(flow.step == .checking)
        #expect(flow.checksNext)
        #expect(log.acknowledged == 1)
        #expect(log.hidden == 0)
        #expect(log.shown == [true, true, true])

        flow.check()
        #expect(!flow.checksNext)
        #expect(log.shown == [true, true, true])
    }

    @Test func closingCancelsTheNextCheck() {
        flow.checkNext()
        flow.close()
        #expect(!flow.checksNext)
        #expect(flow.step == .idle)
        #expect(log.hidden == 1)
    }

    @Test(arguments: [BridgeUpdateFlow.Choice.later, .skip, .install])
    func anOfferReplacesTheNextCheck(_ choice: BridgeUpdateFlow.Choice) {
        flow.checkNext()
        find("0.1.15")
        #expect(!flow.checksNext)
        flow.choose(choice)
        #expect(!flow.checksNext)
        #expect(log.choices == [choice])
    }

    @Test func aResultOrAnErrorReplacesTheNextCheck() {
        flow.checkNext()
        flow.finish(.upToDate)
        #expect(!flow.checksNext)
        flow.close()

        flow.checkNext()
        flow.fail(sparkleError(2001))
        #expect(!flow.checksNext)
    }

    @Test func aCheckThatTakesOverReplacesTheNextCheck() {
        flow.checkNext()
        flow.check { [log] in log.cancelled += 1 }
        #expect(!flow.checksNext)
        flow.close()
        #expect(log.cancelled == 1)
    }

    @Test func anUnreadableFeedIsACheckFailure() {
        flow.check()
        flow.fail(sparkleError(1000))
        guard case .failed(.check, _) = flow.step else {
            Issue.record("Expected a check failure")
            return
        }
    }
}

extension BridgeUpdateFlowTests {
    @Test func aReadyUpdateWaitsAndDoesNotTakeTheFocus() {
        makeReady("0.1.15")
        #expect(flow.isReady)
        #expect(flow.isShown)
        #expect(flow.canClose)
        #expect(log.shown == [false])
        #expect(log.choices.isEmpty)
    }

    @Test(arguments: [BridgeUpdateFlow.Choice.later, .skip, nil])
    func postponingAReadyUpdateKeepsItReady(_ choice: BridgeUpdateFlow.Choice?) {
        makeReady("0.1.15")
        if let choice { flow.choose(choice) } else { flow.close() }
        flow.close()
        #expect(flow.isReady)
        #expect(!flow.isShown)
        #expect(log.hidden == 1)
        #expect(log.choices.isEmpty)
        #expect(flow.offeredVersion == "0.1.15")

        flow.choose(.install)
        #expect(flow.step == .finishingSync)
        #expect(flow.isShown)
        #expect(log.shown == [false, true])
        #expect(log.choices == [.install])
        flow.choose(.install)
        #expect(log.choices == [.install])
    }

    @Test func askingForAPostponedUpdateShowsItAgain() {
        makeReady("0.1.15")
        flow.close()
        flow.reveal()
        #expect(flow.isReady)
        #expect(flow.isShown)
        #expect(log.shown == [false, true])
        flow.close()
        #expect(log.hidden == 2)
        #expect(log.choices.isEmpty)
    }

    @Test func aReadyUpdateThatWasLostIsAnnouncedAgain() {
        find("0.1.15")
        flow.choose(.install)
        makeReady()
        flow.close()
        flow.dismissed()
        #expect(flow.step == .idle)
        #expect(!flow.isPostponed)

        find("0.1.15")
        #expect(flow.step == .available(version: "0.1.15"))
        #expect(log.shown == [false, false, false])
    }

    @Test func aPostponedUpdateThatFailsShowsTheFailure() {
        makeReady("0.1.15")
        flow.close()
        flow.fail(sparkleError(4005))
        guard case .failed(.install, _) = flow.step else {
            Issue.record("Expected an install failure")
            return
        }
        #expect(!flow.isReady)
        #expect(flow.isShown)
        #expect(log.shown == [false, false])
    }

    @Test func isRestartingOnlyAfterTheUserAgrees() {
        #expect(!flow.isRestarting)
        flow.prepare()
        #expect(!flow.isRestarting)
        makeReady("0.1.15")
        #expect(!flow.isRestarting)
        flow.close()
        #expect(!flow.isRestarting)
        flow.choose(.install)
        #expect(flow.isRestarting)
        flow.install()
        #expect(flow.isRestarting)
    }

    @Test(arguments: [4005, 4007])
    func aRestartThatFailsIsOver(_ code: Int) {
        makeReady("0.1.15")
        flow.choose(.install)
        #expect(flow.isRestarting)
        flow.fail(sparkleError(code))
        #expect(!flow.isRestarting)
    }
}
#endif
