import Foundation
import NisabCore
import Testing
import UIKit
@testable import Nisab

@MainActor
struct AppDelegateBackgroundTests {
    private static let resetsAt = Date(timeIntervalSince1970: 1_793_221_200)
    private static let firedAt = resetsAt.addingTimeInterval(-3600)

    private static func payload(recordName: String, fields: [String: Any]) -> [AnyHashable: Any] {
        [
            "ck": [
                "ce": 2,
                "cid": "iCloud.com.SamuraiStudios.Nisab",
                "nid": "00000000-0000-0000-0000-000000000004",
                "qry": [
                    "dbs": 2,
                    "fo": 1,
                    "rid": recordName,
                    "sid": "alert-created",
                    "zid": "_defaultZone",
                    "zoid": "_defaultOwner",
                    "af": fields,
                ] as [String: Any],
            ] as [String: Any],
            "aps": ["content-available": 1],
        ]
    }

    private static func thresholdPayload() -> [AnyHashable: Any] {
        let key = AlertKey.make(provider: "claude", window: "session", rule: .sessionThreshold, threshold: 80, resetsAt: resetsAt)
        return payload(recordName: "alert-" + key, fields: [
            "provider": "claude",
            "windowResetsAt": NSNumber(value: resetsAt.timeIntervalSince1970),
            "firedAt": NSNumber(value: firedAt.timeIntervalSince1970),
        ])
    }

    private static func deliver(_ payload: [AnyHashable: Any], to delegate: AppDelegate) async -> UIBackgroundFetchResult? {
        let (completed, continuation) = AsyncStream.makeStream(of: UIBackgroundFetchResult.self)
        delegate.application(UIApplication.shared, didReceiveRemoteNotification: payload) { continuation.yield($0) }
        for await result in completed {
            return result
        }
        return nil
    }

    private static func delegate(center: FakeFallbackCenter, defaults: UserDefaults) -> AppDelegate {
        let delegate = AppDelegate()
        delegate.settingsDefaults = defaults
        let now = firedAt
        delegate.scheduler = ResetFallbackScheduler(center: center) { now }
        return delegate
    }

    @Test func resetPushWithoutKindCancelsPending() async throws {
        let key = AlertKey.make(provider: "claude", window: "session", rule: .sessionReset, threshold: nil, resetsAt: Self.resetsAt)
        let pending = FallbackReminder(
            provider: "claude",
            resetsAt: Self.resetsAt,
            observedAt: Self.firedAt,
            fireDate: Self.resetsAt.addingTimeInterval(SessionResetFallback.fireDelay),
            title: "Claude session",
            body: "Reset — 5 hours available"
        )
        let center = FakeFallbackCenter(pending: [pending])
        let delegate = Self.delegate(center: center, defaults: try #require(UserDefaults(suiteName: UUID().uuidString)))

        let result = await Self.deliver(Self.payload(recordName: "alert-" + key, fields: ["provider": "claude"]), to: delegate)

        #expect(result == .newData)
        #expect(await center.removed == ["session-reset-fallback.claude"])
    }

    @Test func thresholdPushWithoutHandlerUsesMirroredSettings() async throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        AlertSettingsMirror.write(.defaults, to: defaults)
        let center = FakeFallbackCenter()
        let delegate = Self.delegate(center: center, defaults: defaults)
        let (received, receivedContinuation) = AsyncStream.makeStream(of: AlertPush.self)
        var receivedIterator = received.makeAsyncIterator()

        let result = await Self.deliver(Self.thresholdPayload(), to: delegate)

        #expect(result == .newData)
        let added = await center.added
        #expect(added.map(\.identifier) == ["session-reset-fallback.claude"])
        #expect(added.first?.fireDate == Self.resetsAt.addingTimeInterval(SessionResetFallback.fireDelay))
        delegate.onAlertPush = { receivedContinuation.yield($0) }
        #expect(await receivedIterator.next()?.kind == .sessionThreshold)
    }

    @Test func thresholdPushWithoutMirrorOnlyBuffers() async throws {
        let center = FakeFallbackCenter()
        let delegate = Self.delegate(center: center, defaults: try #require(UserDefaults(suiteName: UUID().uuidString)))
        let (received, receivedContinuation) = AsyncStream.makeStream(of: AlertPush.self)
        var receivedIterator = received.makeAsyncIterator()

        _ = await Self.deliver(Self.thresholdPayload(), to: delegate)

        #expect(await center.added.isEmpty)
        delegate.onAlertPush = { receivedContinuation.yield($0) }
        #expect(await receivedIterator.next()?.kind == .sessionThreshold)
    }

    @Test(.timeLimit(.minutes(1))) func remoteNotificationCompletesAfterDeadline() async {
        let delegate = AppDelegate()
        delegate.refreshDeadline = .milliseconds(50)
        let (entered, enteredContinuation) = AsyncStream.makeStream(of: Void.self)
        var enteredIterator = entered.makeAsyncIterator()
        var resume: CheckedContinuation<Void, Never>?
        var refreshed = false
        delegate.onAlertPush = { _ in }
        delegate.onAlertReceived = {
            await withCheckedContinuation { continuation in
                resume = continuation
                enteredContinuation.yield()
            }
            refreshed = true
        }

        let result = await Self.deliver([:], to: delegate)
        await enteredIterator.next()

        #expect(result == .newData)
        #expect(!refreshed)
        resume?.resume()
    }
}
