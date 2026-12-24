import Foundation

public enum Freshness {
    public static let staleAfter: TimeInterval = 660

    public static func isStale(generatedAt: Date, now: Date) -> Bool {
        now.timeIntervalSince(generatedAt) > staleAfter
    }
}
