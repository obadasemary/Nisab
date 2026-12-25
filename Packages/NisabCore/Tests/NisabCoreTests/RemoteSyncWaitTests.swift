import Foundation
import Testing
@testable import NisabCore

struct RemoteSyncWaitTests {
    private let t0 = Date(timeIntervalSince1970: 1_793_214_000)

    private func wait() -> RemoteSyncWait {
        RemoteSyncWait(requestID: "r1", startedAt: t0, snapshotAt: t0 - 100, heartbeatAt: t0 - 100)
    }

    private func reading(
        snapshotAt: Date? = nil,
        heartbeatAt: Date? = nil,
        error: String? = nil,
        allowsSync: Bool = true,
        readsMacs: Bool = true,
        requestID: String? = "r1",
        taken: String? = nil
    ) -> RemoteSyncWait.Reading {
        let mac = RemoteMac(id: "a", name: "Mac", helperVersion: "0.2", allowsSync: allowsSync, lastRequestID: taken, updatedAt: t0 - 100)
        return RemoteSyncWait.Reading(
            snapshotAt: snapshotAt ?? t0 - 100,
            heartbeat: Heartbeat(lastSeenAt: heartbeatAt ?? t0 - 100, macName: "Mac", helperVersion: "0.2", lastError: error),
            macs: readsMacs ? [mac] : nil,
            requestID: requestID
        )
    }

    @Test func numbersFromBeforeTheTapAreNotDone() {
        var wait = wait()
        #expect(wait.step(reading(), now: t0 + 5) == .asking)
        #expect(wait.step(reading(snapshotAt: t0 - 99), now: t0 + 10) == .done)
    }

    @Test func firstNumbersAreDone() {
        var wait = RemoteSyncWait(requestID: "r1", startedAt: t0, snapshotAt: nil, heartbeatAt: t0 - 100)
        #expect(wait.step(reading(snapshotAt: t0 - 200), now: t0 + 5) == .done)
    }

    @Test func followsTheRequestThatReplacedIt() {
        var wait = wait()
        #expect(wait.step(reading(requestID: "r2"), now: t0 + 110) == .asking)
        #expect(wait.step(reading(requestID: "r2"), now: t0 + 200) == .asking)
        #expect(wait.step(reading(requestID: "r2", taken: "r2"), now: t0 + 225) == .syncing(macName: "Mac"))
    }

    @Test func missingRequestKeepsWaiting() {
        var wait = wait()
        #expect(wait.step(reading(requestID: nil, taken: "r1"), now: t0 + 30) == .syncing(macName: "Mac"))
    }

    @Test func offlinePhoneDoesNotBlameTheMac() {
        var wait = wait()
        #expect(wait.step(nil, now: t0 + 119) == .asking)
        #expect(wait.step(nil, now: t0 + 120) == .unreachable)
    }

    @Test func offlinePhoneWaitsLongerOnceTaken() {
        var wait = wait()
        #expect(wait.step(reading(taken: "r1"), now: t0 + 30) == .syncing(macName: "Mac"))
        #expect(wait.step(nil, now: t0 + 419) == .syncing(macName: "Mac"))
        #expect(wait.step(nil, now: t0 + 420) == .unreachable)
    }

    @Test func unreadableMacsStillEndInAMessage() {
        var asking = wait()
        #expect(asking.step(reading(readsMacs: false), now: t0 + 119) == .asking)
        #expect(asking.step(reading(readsMacs: false), now: t0 + 120) == .noAnswer)

        var syncing = wait()
        #expect(syncing.step(reading(taken: "r1"), now: t0 + 30) == .syncing(macName: "Mac"))
        #expect(syncing.step(reading(readsMacs: false), now: t0 + 419) == .syncing(macName: "Mac"))
        #expect(syncing.step(reading(readsMacs: false), now: t0 + 420) == .slow)
    }

    @Test func newNumbersCountWithoutTheMacs() {
        var wait = wait()
        #expect(wait.step(reading(snapshotAt: t0 + 30, readsMacs: false), now: t0 + 35) == .done)
    }

    @Test func anotherRequestStartsOverWithoutTheMacs() {
        var wait = wait()
        #expect(wait.step(reading(taken: "r1"), now: t0 + 30) == .syncing(macName: "Mac"))
        #expect(wait.step(reading(readsMacs: false, requestID: "r2"), now: t0 + 40) == .asking)
        #expect(wait.step(reading(readsMacs: false, requestID: "r2"), now: t0 + 160) == .noAnswer)
    }

    @Test func noAnswerAfterTwoMinutes() {
        var wait = wait()
        #expect(wait.step(reading(), now: t0 + 119) == .asking)
        #expect(wait.step(reading(), now: t0 + 120) == .noAnswer)
    }

    @Test func slowAfterSevenMinutes() {
        var wait = wait()
        #expect(wait.step(reading(taken: "r1"), now: t0 + 419) == .syncing(macName: "Mac"))
        #expect(wait.step(reading(taken: "r1"), now: t0 + 420) == .slow)
    }

    @Test func onlyANewErrorIsAFailure() {
        var wait = wait()
        #expect(wait.step(reading(error: "Old"), now: t0 + 5) == .asking)
        #expect(wait.step(reading(heartbeatAt: t0 + 6, error: ""), now: t0 + 10) == .asking)
        #expect(wait.step(reading(heartbeatAt: t0 + 6, error: "New"), now: t0 + 15) == .failed)
    }

    @Test func switchedOffEndsTheWait() {
        var wait = wait()
        #expect(wait.step(reading(), now: t0 + 5) == .asking)
        #expect(wait.step(reading(allowsSync: false), now: t0 + 10) == .switchedOff)
    }

    @Test func onlyAskingAndSyncingContinue() {
        #expect(!RemoteSyncWait.Step.asking.isFinal)
        #expect(!RemoteSyncWait.Step.syncing(macName: "Mac").isFinal)
        for step in [RemoteSyncWait.Step.done, .failed, .noAnswer, .slow, .switchedOff, .unreachable] {
            #expect(step.isFinal)
        }
    }
}
