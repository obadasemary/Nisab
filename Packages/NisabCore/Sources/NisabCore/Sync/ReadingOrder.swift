import Foundation

public enum ReadingOrder {
    public static let clockTolerance: TimeInterval = 300

    public static func accepts(_ new: Date, over saved: Date?, now: Date) -> Bool {
        guard let saved else { return true }
        return new > saved || saved.timeIntervalSince(now) > clockTolerance
    }
}
