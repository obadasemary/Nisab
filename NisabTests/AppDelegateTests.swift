import NisabCore
import Testing
import UIKit
@testable import Nisab

@MainActor
struct AppDelegateTests {
    @Test func providerTappedBeforeHandlerIsDeliveredOnceHandlerIsSet() {
        let delegate = AppDelegate()
        var opened: [String] = []

        delegate.open("claude")
        delegate.onOpenProvider = { opened.append($0) }
        delegate.onOpenProvider = { opened.append($0) }

        #expect(opened == ["claude"])
    }

    @Test func providerIsDeliveredDirectlyWhenHandlerIsSet() {
        let delegate = AppDelegate()
        var opened: [String] = []
        delegate.onOpenProvider = { opened.append($0) }

        delegate.open("codex")

        #expect(opened == ["codex"])
    }

    private static func push(_ recordName: String) -> AlertPush {
        AlertPush(recordName: recordName, provider: "claude", kind: .sessionReset, windowResetsAt: nil, threshold: nil, firedAt: nil)
    }

    @Test func pushBeforeHandlerIsBuffered() async {
        let delegate = AppDelegate()
        delegate.scheduler = ResetFallbackScheduler(center: FakeFallbackCenter())
        let first = Self.push("alert-first")
        let second = Self.push("alert-second")
        let (received, continuation) = AsyncStream.makeStream(of: AlertPush.self)
        var iterator = received.makeAsyncIterator()

        await delegate.receive(first)
        delegate.onAlertPush = { continuation.yield($0) }
        #expect(await iterator.next() == first)

        delegate.onAlertPush = { continuation.yield($0) }
        await delegate.receive(second)
        #expect(await iterator.next() == second)
    }

    @Test func remoteNotificationAwaitsRefreshBeforeCompleting() async {
        let delegate = AppDelegate()
        delegate.refreshDeadline = .never
        let (entered, enteredContinuation) = AsyncStream.makeStream(of: Void.self)
        let (completed, completedContinuation) = AsyncStream.makeStream(of: UIBackgroundFetchResult.self)
        var enteredIterator = entered.makeAsyncIterator()
        var completedIterator = completed.makeAsyncIterator()
        var resume: CheckedContinuation<Void, Never>?
        var results: [UIBackgroundFetchResult] = []
        delegate.onAlertPush = { _ in }
        delegate.onAlertReceived = {
            await withCheckedContinuation { continuation in
                resume = continuation
                enteredContinuation.yield()
            }
        }

        delegate.application(UIApplication.shared, didReceiveRemoteNotification: [:]) { result in
            results.append(result)
            completedContinuation.yield(result)
        }
        await enteredIterator.next()
        #expect(results.isEmpty)

        resume?.resume()
        #expect(await completedIterator.next() == .newData)
        #expect(results == [.newData])
    }

    @Test func resetPushWithoutHandlerCancelsPending() async {
        let resetsAt = Date(timeIntervalSince1970: 1_793_221_200)
        let key = AlertKey.make(provider: "claude", window: "session", rule: .sessionReset, threshold: nil, resetsAt: resetsAt)
        let pending = FallbackReminder(
            provider: "claude",
            resetsAt: resetsAt,
            observedAt: resetsAt.addingTimeInterval(-3600),
            fireDate: resetsAt.addingTimeInterval(SessionResetFallback.fireDelay),
            title: "Claude session",
            body: "Reset — 5 hours available"
        )
        let center = FakeFallbackCenter(pending: [pending])
        let delegate = AppDelegate()
        delegate.scheduler = ResetFallbackScheduler(center: center) { resetsAt.addingTimeInterval(300) }
        let payload: [AnyHashable: Any] = [
            "ck": [
                "ce": 2,
                "cid": "iCloud.com.SamuraiStudios.Nisab",
                "nid": "00000000-0000-0000-0000-000000000002",
                "qry": [
                    "dbs": 2,
                    "fo": 1,
                    "rid": "alert-" + key,
                    "sid": "alert-created",
                    "zid": "_defaultZone",
                    "zoid": "_defaultOwner",
                    "af": ["provider": "claude", "kind": "session.reset"],
                ] as [String: Any],
            ] as [String: Any],
            "aps": ["content-available": 1],
        ]
        let (completed, completedContinuation) = AsyncStream.makeStream(of: UIBackgroundFetchResult.self)
        var completedIterator = completed.makeAsyncIterator()
        let (received, receivedContinuation) = AsyncStream.makeStream(of: AlertPush.self)
        var receivedIterator = received.makeAsyncIterator()

        delegate.application(UIApplication.shared, didReceiveRemoteNotification: payload) { completedContinuation.yield($0) }

        #expect(await completedIterator.next() == .newData)
        #expect(await center.removed == ["session-reset-fallback.claude"])
        delegate.onAlertPush = { receivedContinuation.yield($0) }
        #expect(await receivedIterator.next()?.recordName == "alert-" + key)
    }

    @Test func presentingDoesNotWaitForRefresh() async {
        let delegate = AppDelegate()
        let (entered, enteredContinuation) = AsyncStream.makeStream(of: Void.self)
        var enteredIterator = entered.makeAsyncIterator()
        var resume: CheckedContinuation<Void, Never>?
        var events: [String] = []
        delegate.onAlertPush = { _ in events.append("push") }
        delegate.onAlertReceived = {
            await withCheckedContinuation { continuation in
                resume = continuation
                enteredContinuation.yield()
            }
            events.append("refreshed")
        }

        await delegate.present(Self.push("alert-shown"))
        events.append("presented")
        await enteredIterator.next()

        #expect(events == ["push", "presented"])
        resume?.resume()
    }

    @Test func tapOpensProviderBeforeHandlingPush() async {
        let delegate = AppDelegate()
        var events: [String] = []
        delegate.onOpenProvider = { events.append("open \($0)") }
        delegate.onAlertPush = { _ in events.append("push") }

        await delegate.respond(to: Self.push("alert-tapped"), provider: "claude")

        #expect(events == ["open claude", "push"])
    }
}
