import Foundation

public enum LocalPace {
    public static let minimumElapsedFraction = 0.05

    public static func estimate(_ window: RateWindow, now: Date) -> Pace? {
        guard let resetsAt = window.resetsAt, let minutes = window.windowMinutes, minutes > 0 else { return nil }
        let duration = Double(minutes) * 60
        let remaining = resetsAt.timeIntervalSince(now)
        let elapsed = duration - remaining
        guard remaining > 0, elapsed >= duration * minimumElapsedFraction else { return nil }
        let used = window.usedPercent
        let expected = elapsed / duration * 100
        let eta: Int? = used > 0 ? Int(max(0, (100 - used) * elapsed / used).rounded()) : nil
        return Pace(
            deltaPercent: Int((used - expected).rounded()),
            expectedUsedPercent: Int(expected.rounded()),
            etaSeconds: eta,
            willLastToReset: eta.map { Double($0) >= remaining } ?? true,
            stage: .unknown,
            summary: ""
        )
    }
}
