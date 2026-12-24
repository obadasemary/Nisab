import Foundation
import Testing
@testable import NisabCore

private let resetTime = Date(timeIntervalSince1970: 1_793_214_000)

private func iso(_ date: Date) -> String {
    ISO8601DateFormatter().string(from: date)
}

private func resetBody(
    newResetsAt: Date,
    at: Date,
    windowMinutes: Int? = 300,
    previousMinutes: Int? = 300
) throws -> String? {
    let minutes = windowMinutes.map { ", \"windowMinutes\": \($0)" } ?? ""
    let secondary = windowMinutes == nil
        ? ", \"secondary\": {\"usedPercent\": 10, \"resetsAt\": \"\(iso(resetTime.addingTimeInterval(86_400)))\", \"windowMinutes\": 10080}"
        : ""
    let json = """
    [{"provider": "claude", "usage": {"primary": {"usedPercent": 2, "resetsAt": "\(iso(newResetsAt))"\(minutes)}\(secondary)}}]
    """
    let snapshot = try UsageSnapshot(generatedAt: at, cliVersion: "0.84.0", macName: "mbp", usageJSON: Data(json.utf8))
    let previous = SessionObservation(
        usedPercent: 85,
        resetsAt: resetTime,
        windowMinutes: previousMinutes,
        observedAt: resetTime.addingTimeInterval(-600)
    )
    return AlertRules.evaluate(snapshot, previous: ["claude": previous], settings: .defaults)
        .first { $0.event.kind == .sessionReset }?.event.body
}

struct AlertRulesResetTests {
    @Test func fullWindowAtFifteenMinuteBoundary() throws {
        let at = resetTime.addingTimeInterval(3600)
        let body = try resetBody(newResetsAt: at.addingTimeInterval(300 * 60 - 15 * 60), at: at)
        #expect(body == "Reset — 5 hours available")
    }

    @Test func remainingTimeJustPastBoundary() throws {
        let at = resetTime.addingTimeInterval(3600)
        let body = try resetBody(newResetsAt: at.addingTimeInterval(300 * 60 - 15 * 60 - 1), at: at)
        #expect(body == "Reset — 4h 44m available")
    }

    @Test func lateResetShowsTimeLeftInNewWindow() throws {
        let at = resetTime.addingTimeInterval(3 * 3600)
        let body = try resetBody(newResetsAt: resetTime.addingTimeInterval(5 * 3600), at: at)
        #expect(body == "Reset — 2h available")
    }

    @Test func unknownWindowLengthKeepsGenericCopy() throws {
        let at = resetTime.addingTimeInterval(3 * 3600)
        let body = try resetBody(newResetsAt: resetTime.addingTimeInterval(5 * 3600), at: at, windowMinutes: nil, previousMinutes: nil)
        #expect(body == "Reset — a new window is available")
    }
}
