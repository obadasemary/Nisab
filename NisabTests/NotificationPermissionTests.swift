import Foundation
import Synchronization
import Testing
import UserNotifications
@testable import Nisab

final class FakeNotificationCenter: NotificationCenterClient {
    private struct State {
        var status: UNAuthorizationStatus
        var grants: Bool
        var events: [String] = []
        var gate: Gate?
    }

    private let state: Mutex<State>

    init(status: UNAuthorizationStatus, grants: Bool = true) {
        state = Mutex(State(status: status, grants: grants))
    }

    var events: [String] { state.withLock { $0.events } }
    var requests: Int { state.withLock { $0.events.filter { $0 == "request" }.count } }

    func set(_ status: UNAuthorizationStatus) { state.withLock { $0.status = status } }
    func holdNextStatus(at gate: Gate) { state.withLock { $0.gate = gate } }

    func authorizationStatus() async -> UNAuthorizationStatus {
        let (status, gate) = state.withLock { s in
            s.events.append("status")
            defer { s.gate = nil }
            return (s.status, s.gate)
        }
        await gate?.pass()
        return status
    }

    func requestAuthorization() async throws -> Bool {
        state.withLock { s in
            s.events.append("request")
            s.status = s.grants ? .authorized : .denied
            return s.grants
        }
    }
}

@MainActor
private final class FakeSubscription {
    var isSaved = false
}

@MainActor
struct NotificationPermissionTests {
    private func permission(_ client: FakeNotificationCenter, counter: CallCounter) -> NotificationPermission {
        NotificationPermission(client: client) {
            counter.count += 1
            return true
        }
    }

    @Test func failedSubscriptionIsReportedUntilARetryWorks() async {
        let subscription = FakeSubscription()
        let permission = NotificationPermission(client: FakeNotificationCenter(status: .authorized)) { subscription.isSaved }

        await permission.refresh()
        #expect(permission.deliveryFailed)

        subscription.isSaved = true
        await permission.refresh()
        #expect(!permission.deliveryFailed)
    }

    @Test(arguments: [(UNAuthorizationStatus.authorized, true), (.denied, false)])
    func failedRemoteRegistrationIsReportedOnlyWhenAllowed(status: UNAuthorizationStatus, reported: Bool) async {
        let permission = permission(FakeNotificationCenter(status: status), counter: CallCounter())
        permission.remoteRegistrationFailed = true

        await permission.refresh()

        #expect(permission.deliveryFailed == reported)
    }

    @Test(arguments: [false, true])
    func activationAsksOnlyAfterSetup(setupCompleted: Bool) async {
        let client = FakeNotificationCenter(status: .notDetermined)
        let permission = permission(client, counter: CallCounter())

        await permission.activate(setupCompleted: setupCompleted)

        #expect(client.requests == (setupCompleted ? 1 : 0))
        #expect(permission.state == (setupCompleted ? .granted : .notDetermined))
    }

    @Test(arguments: [
        (UNAuthorizationStatus.notDetermined, NotificationPermission.State.notDetermined),
        (.denied, .denied),
        (.authorized, .granted),
        (.provisional, .granted),
        (.ephemeral, .granted),
    ])
    func refreshMapsStatus(status: UNAuthorizationStatus, expected: NotificationPermission.State) async {
        let counter = CallCounter()
        let permission = permission(FakeNotificationCenter(status: status), counter: counter)
        #expect(permission.state == .unknown)

        await permission.refresh()

        #expect(permission.state == expected)
        #expect(counter.count == (expected == .granted ? 1 : 0))
    }

    @Test func requestIfNeededReadsStatusFirstThenAsksOnce() async {
        let client = FakeNotificationCenter(status: .notDetermined)
        let counter = CallCounter()
        let permission = permission(client, counter: counter)

        await permission.requestIfNeeded()

        #expect(client.events.first == "status")
        #expect(client.requests == 1)
        #expect(permission.state == .granted)
        #expect(counter.count == 1)
    }

    @Test func refusedRequestEndsDenied() async {
        let client = FakeNotificationCenter(status: .notDetermined, grants: false)
        let counter = CallCounter()
        let permission = permission(client, counter: counter)

        await permission.requestIfNeeded()

        #expect(client.requests == 1)
        #expect(permission.state == .denied)
        #expect(counter.count == 0)
    }

    @Test func deniedNeverAsks() async {
        let client = FakeNotificationCenter(status: .denied)
        let counter = CallCounter()
        let permission = permission(client, counter: counter)

        await permission.requestIfNeeded()
        await permission.requestIfNeeded()

        #expect(client.requests == 0)
        #expect(permission.state == .denied)
        #expect(counter.count == 0)
    }

    @Test func readingThePermissionChangesNothing() async {
        let client = FakeNotificationCenter(status: .authorized)
        let counter = CallCounter()
        let permission = permission(client, counter: counter)

        #expect(await permission.isGrantedNow())
        client.set(.denied)
        #expect(await !permission.isGrantedNow())

        #expect(permission.state == .unknown)
        #expect(counter.count == 0)
        #expect(client.requests == 0)
    }

    @Test func grantedDoesNotAskAgain() async {
        let client = FakeNotificationCenter(status: .authorized)
        let counter = CallCounter()
        let permission = permission(client, counter: counter)

        await permission.requestIfNeeded()

        #expect(client.requests == 0)
        #expect(permission.state == .granted)
        #expect(counter.count == 1)
    }
}
