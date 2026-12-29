import Foundation

public struct AlertSettings: Sendable, Equatable, Codable {
    public var weeklyDeficitEnabled: Bool
    public var weeklyDeficitPoints: Int
    public var runsOutEnabled: Bool
    public var runsOutLeadHours: Int
    public var sessionThresholds: [Int]
    public var sessionResetEnabled: Bool
    public var disabledProviders: [String]
    public var updatedAt: Date?
    public var quietHoursEnabled: Bool
    public var quietStartMinute: Int
    public var quietEndMinute: Int
    public var quietTimeZone: String?

    public init(
        weeklyDeficitEnabled: Bool = true,
        weeklyDeficitPoints: Int = 5,
        runsOutEnabled: Bool = true,
        runsOutLeadHours: Int = 24,
        sessionThresholds: [Int] = [80, 100],
        sessionResetEnabled: Bool = true,
        disabledProviders: [String] = [],
        updatedAt: Date? = nil,
        quietHoursEnabled: Bool = false,
        quietStartMinute: Int = 1320,
        quietEndMinute: Int = 420,
        quietTimeZone: String? = nil
    ) {
        self.weeklyDeficitEnabled = weeklyDeficitEnabled
        self.weeklyDeficitPoints = weeklyDeficitPoints
        self.runsOutEnabled = runsOutEnabled
        self.runsOutLeadHours = runsOutLeadHours
        self.sessionThresholds = sessionThresholds
        self.sessionResetEnabled = sessionResetEnabled
        self.disabledProviders = disabledProviders
        self.updatedAt = updatedAt
        self.quietHoursEnabled = quietHoursEnabled
        self.quietStartMinute = quietStartMinute
        self.quietEndMinute = quietEndMinute
        self.quietTimeZone = quietTimeZone
    }

    private enum CodingKeys: String, CodingKey {
        case weeklyDeficitEnabled, weeklyDeficitPoints, runsOutEnabled, runsOutLeadHours
        case sessionThresholds, sessionResetEnabled, disabledProviders, updatedAt
        case quietHoursEnabled, quietStartMinute, quietEndMinute, quietTimeZone
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AlertSettings()
        weeklyDeficitEnabled = try c.decodeIfPresent(Bool.self, forKey: .weeklyDeficitEnabled) ?? d.weeklyDeficitEnabled
        weeklyDeficitPoints = try c.decodeIfPresent(Int.self, forKey: .weeklyDeficitPoints) ?? d.weeklyDeficitPoints
        runsOutEnabled = try c.decodeIfPresent(Bool.self, forKey: .runsOutEnabled) ?? d.runsOutEnabled
        runsOutLeadHours = try c.decodeIfPresent(Int.self, forKey: .runsOutLeadHours) ?? d.runsOutLeadHours
        sessionThresholds = try c.decodeIfPresent([Int].self, forKey: .sessionThresholds) ?? d.sessionThresholds
        sessionResetEnabled = try c.decodeIfPresent(Bool.self, forKey: .sessionResetEnabled) ?? d.sessionResetEnabled
        disabledProviders = try c.decodeIfPresent([String].self, forKey: .disabledProviders) ?? d.disabledProviders
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt)
        quietHoursEnabled = try c.decodeIfPresent(Bool.self, forKey: .quietHoursEnabled) ?? d.quietHoursEnabled
        quietStartMinute = try c.decodeIfPresent(Int.self, forKey: .quietStartMinute) ?? d.quietStartMinute
        quietEndMinute = try c.decodeIfPresent(Int.self, forKey: .quietEndMinute) ?? d.quietEndMinute
        quietTimeZone = try c.decodeIfPresent(String.self, forKey: .quietTimeZone)
    }

    public static let defaults = AlertSettings()
    public static let sessionThresholdChoices = [50, 60, 70, 80, 90, 95, 100]
    public static let deficitRange = 1...50
    public static let runsOutLeadRange = 6...96
    public static let runsOutLeadStep = 6
    public static let quietMinuteRange = 0...1439

    public var lowestSessionThreshold: Int {
        sessionThresholds.min() ?? 80
    }

    public func isEnabled(provider: String) -> Bool {
        !disabledProviders.contains(provider)
    }

    public var hasQuietHours: Bool {
        quietHoursEnabled && quietStartMinute != quietEndMinute
    }

    var alertsOnSessions: Bool { !sessionThresholds.isEmpty || sessionResetEnabled }
    var alertsOnLongWindows: Bool { weeklyDeficitEnabled || runsOutEnabled }

    public func isQuiet(at date: Date) -> Bool {
        guard hasQuietHours else { return false }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: quietTimeZone ?? "") ?? .current
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        if quietStartMinute < quietEndMinute {
            return minute >= quietStartMinute && minute < quietEndMinute
        }
        return minute >= quietStartMinute || minute < quietEndMinute
    }

    public func clamped() -> AlertSettings {
        var s = self
        s.weeklyDeficitPoints = min(max(weeklyDeficitPoints, Self.deficitRange.lowerBound), Self.deficitRange.upperBound)
        s.runsOutLeadHours = min(max(runsOutLeadHours, Self.runsOutLeadRange.lowerBound), Self.runsOutLeadRange.upperBound)
        s.sessionThresholds = Array(Set(sessionThresholds).intersection(Self.sessionThresholdChoices)).sorted()
        s.quietStartMinute = min(max(quietStartMinute, Self.quietMinuteRange.lowerBound), Self.quietMinuteRange.upperBound)
        s.quietEndMinute = min(max(quietEndMinute, Self.quietMinuteRange.lowerBound), Self.quietMinuteRange.upperBound)
        return s
    }
}
