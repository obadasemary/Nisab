import Foundation
import Testing
@testable import NisabCore

struct RemoteAvailabilityTests {
    private let now = Date(timeIntervalSince1970: 1_793_214_000)
    private let day: TimeInterval = 86_400

    private func mac(_ id: String = "a", allowsSync: Bool = true, daysOld: Double = 0) -> RemoteMac {
        let date = now.addingTimeInterval(-daysOld * day)
        return RemoteMac(id: id, name: "Mac", helperVersion: "0.2", allowsSync: allowsSync, lastRequestID: nil, updatedAt: date)
    }

    private func heartbeat(daysOld: Double = 0) -> Heartbeat {
        Heartbeat(lastSeenAt: now.addingTimeInterval(-daysOld * day), macName: "Mac", helperVersion: "0.2", lastError: nil)
    }

    @Test func sleepingMacStillCounts() {
        #expect(RemoteAvailability(macs: [mac(daysOld: 10)], heartbeat: heartbeat(daysOld: 10)) == .on)
    }

    @Test func retiredMacStopsCounting() {
        #expect(RemoteAvailability(macs: [mac(daysOld: 3)], heartbeat: heartbeat()) == .on)
        #expect(RemoteAvailability(macs: [mac(daysOld: 4)], heartbeat: heartbeat()) == .needsUpdate)
    }

    @Test func anyCurrentMacIsEnough() {
        #expect(RemoteAvailability(macs: [mac("a", allowsSync: false), mac("b")], heartbeat: heartbeat()) == .on)
    }

    @Test func retiredMacDoesNotTurnItOn() {
        #expect(RemoteAvailability(macs: [mac("a", allowsSync: false), mac("b", daysOld: 4)], heartbeat: heartbeat()) == .off)
    }

    @Test func allOff() {
        let macs = [mac("a", allowsSync: false), mac("b", allowsSync: false)]
        #expect(RemoteAvailability(macs: macs, heartbeat: heartbeat()) == .off)
    }

    @Test func noHeartbeatIsUnknown() {
        #expect(RemoteAvailability(macs: [mac()], heartbeat: nil) == .unknown)
        #expect(RemoteAvailability.current([mac()], heartbeat: nil).isEmpty)
    }
}
