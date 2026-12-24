import Foundation

public enum AlertKey {
    public static func make(provider: String, window: String, rule: AlertRule, threshold: Int?, resetsAt: Date) -> String {
        key(provider: provider, window: window, rule: rule, threshold: threshold, hour: roundedHour(resetsAt))
    }

    public static func lookupKeys(provider: String, window: String, rule: AlertRule, threshold: Int?, resetsAt: Date) -> [String] {
        let hour = roundedHour(resetsAt)
        return [hour, hour - 3600, hour + 3600].map {
            key(provider: provider, window: window, rule: rule, threshold: threshold, hour: $0)
        }
    }

    public static func parse(_ key: String) -> (rule: AlertRule, threshold: Int?)? {
        for rule in AlertRule.allCases {
            guard let range = key.range(of: "." + rule.rawValue + ".") else { continue }
            let tail = key[range.upperBound...].split(separator: ".")
            guard rule == .sessionThreshold, tail.count == 2 else { return (rule, nil) }
            return (rule, Int(tail[0]))
        }
        return nil
    }

    public static func isMainSession(_ key: String, provider: String) -> Bool {
        key.hasPrefix("\(provider).\(AlertRules.mainSessionID).")
    }

    private static func roundedHour(_ date: Date) -> TimeInterval {
        (date.timeIntervalSince1970 / 3600).rounded() * 3600
    }

    private static func key(provider: String, window: String, rule: AlertRule, threshold: Int?, hour: TimeInterval) -> String {
        let parts = [provider, window, rule.rawValue] + (threshold.map { [String($0)] } ?? []) + [hourStamp(hour)]
        return parts.joined(separator: ".")
    }

    private static func hourStamp(_ hour: TimeInterval) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let c = calendar.dateComponents([.year, .month, .day, .hour], from: Date(timeIntervalSince1970: hour))
        return String(format: "%04d%02d%02d%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0)
    }
}
