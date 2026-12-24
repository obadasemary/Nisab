#if os(macOS)
import CoreFoundation
import Foundation

public enum CostBucketTimeZone {
    public static let preferenceKey = "tokenCostUsageBucketTimeZone"
    public static let domains = ["com.steipete.codexbar", "com.steipete.codexbar.debug"]

    public static func resolve(_ identifier: String?, fallback: TimeZone = .current) -> TimeZone {
        guard let trimmed = identifier?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return fallback
        }
        return TimeZone(identifier: trimmed) ?? fallback
    }

    public static func current() -> TimeZone {
        NSTimeZone.resetSystemTimeZone()
        for domain in domains {
            CFPreferencesSynchronize(domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
            if let value = CFPreferencesCopyValue(
                preferenceKey as CFString,
                domain as CFString,
                kCFPreferencesCurrentUser,
                kCFPreferencesAnyHost
            ) as? String, !value.isEmpty {
                return resolve(value)
            }
            if let value = UserDefaults(suiteName: domain)?.string(forKey: preferenceKey), !value.isEmpty {
                return resolve(value)
            }
        }
        return .current
    }
}
#endif
