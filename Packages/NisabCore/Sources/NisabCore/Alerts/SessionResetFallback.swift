import Foundation

public enum SessionResetFallback {
    public static let fireDelay: TimeInterval = 1200
    public static let macNotifyWindow: TimeInterval = 600
    public static let macNotifyMargin: TimeInterval = 60
    public static let identifierPrefix = "session-reset-fallback."

    public static func reminder(
        for usage: ProviderUsage,
        observedAt: Date,
        settings: AlertSettings,
        now: Date,
        locale: Locale = DisplayLocale.current
    ) -> FallbackReminder? {
        let settings = settings.clamped()
        guard usage.error == nil,
              let window = AlertRules.sessionWindow(usage),
              let resetsAt = window.resetsAt,
              window.usedPercent >= Double(settings.lowestSessionThreshold)
        else { return nil }
        return reminder(
            provider: usage.provider,
            windowMinutes: window.windowMinutes,
            resetsAt: resetsAt,
            observedAt: observedAt,
            primaryLabel: usage.primaryLabel,
            settings: settings,
            now: now,
            locale: locale
        )
    }

    public static func reminder(
        provider: String,
        windowMinutes: Int?,
        resetsAt: Date,
        observedAt: Date,
        primaryLabel: String,
        settings: AlertSettings,
        now: Date,
        locale: Locale = DisplayLocale.current
    ) -> FallbackReminder? {
        let settings = settings.clamped()
        let fireDate = resetsAt.addingTimeInterval(fireDelay)
        guard settings.sessionResetEnabled,
              settings.isEnabled(provider: provider),
              resetsAt > observedAt,
              fireDate > now,
              !settings.isQuiet(at: fireDate)
        else { return nil }
        let message = AlertMessage(
            provider: provider,
            windowName: primaryLabel.lowercased(),
            fact: AlertRules.resetFact(minutes: windowMinutes, remaining: TimeInterval((windowMinutes ?? 0) * 60))
        )
        return FallbackReminder(
            provider: provider,
            resetsAt: resetsAt,
            observedAt: observedAt,
            fireDate: fireDate,
            title: message.title(locale: locale),
            body: message.body(locale: locale)
        )
    }

    public static func reconcile(
        pending: [FallbackReminder],
        restored: [FallbackReminder] = [],
        snapshot: UsageSnapshot?,
        settings: AlertSettings,
        now: Date,
        resetAlertKeys: Set<String>,
        isCovered: (_ provider: String, _ resetsAt: Date) -> Bool = { _, _ in false },
        locale: Locale = DisplayLocale.current
    ) -> (add: [FallbackReminder], remove: [String]) {
        func isOver(_ reminder: FallbackReminder) -> Bool {
            isCovered(reminder.provider, reminder.resetsAt)
                || refuses(reminder, settings: settings)
                || snapshot.map { macSawReset(reminder, snapshot: $0, settings: settings) } == true
                || snapshot.map { fellBelowThreshold(reminder, snapshot: $0, settings: settings) } == true
        }
        let surviving = pending.filter { !isOver($0) }
        let remove = pending.filter(isOver).map(\.identifier)
        var add: [FallbackReminder] = []
        for usage in snapshot?.providers ?? [] {
            guard let snapshot else { break }
            guard let desired = reminder(for: usage, observedAt: snapshot.generatedAt, settings: settings, now: now, locale: locale)
            else { continue }
            let current = surviving.filter { $0.provider == desired.provider }.max { $0.observedAt < $1.observedAt }
            guard accept(desired, over: current),
                  !isCovered(desired.provider, desired.resetsAt),
                  !resetAlertKeys.contains(where: { cancels(desired, alertKey: $0, provider: desired.provider) })
            else { continue }
            add.append(desired)
        }
        add += restored.filter { reminder in
            !isOver(reminder) && !(surviving + add).contains { $0.provider == reminder.provider }
                && !resetAlertKeys.contains { cancels(reminder, alertKey: $0, provider: reminder.provider) }
        }
        let added = Set(add.map(\.identifier))
        return (add, remove.filter { !added.contains($0) })
    }

    public static func accept(_ candidate: FallbackReminder, over pending: FallbackReminder?) -> Bool {
        guard let pending else { return true }
        return candidate.observedAt > pending.observedAt
            && candidate.resetsAt >= pending.resetsAt.addingTimeInterval(-AlertRules.resetMinimumShift)
    }

    public static func cancels(_ reminder: FallbackReminder, alertKey: String, provider: String) -> Bool {
        guard provider == reminder.provider else { return false }
        return AlertKey.lookupKeys(provider: provider, window: "session", rule: .sessionReset, threshold: nil, resetsAt: reminder.resetsAt)
            .contains(alertKey)
    }

    static func refuses(_ reminder: FallbackReminder, settings: AlertSettings) -> Bool {
        let settings = settings.clamped()
        return !settings.sessionResetEnabled
            || !settings.isEnabled(provider: reminder.provider)
            || settings.isQuiet(at: reminder.fireDate)
    }

    static func macSawReset(_ reminder: FallbackReminder, snapshot: UsageSnapshot, settings: AlertSettings) -> Bool {
        let settings = settings.clamped()
        let seenAt = snapshot.generatedAt
        guard let usage = snapshot.providers.first(where: { $0.provider == reminder.provider && $0.error == nil }),
              let newResetsAt = AlertRules.sessionWindow(usage)?.resetsAt,
              newResetsAt >= reminder.resetsAt.addingTimeInterval(AlertRules.resetMinimumShift),
              seenAt >= reminder.resetsAt,
              seenAt < reminder.resetsAt.addingTimeInterval(macNotifyWindow - macNotifyMargin)
        else { return false }
        if let updatedAt = settings.updatedAt, updatedAt >= reminder.resetsAt.addingTimeInterval(-macNotifyWindow) {
            return false
        }
        return !minuteChecks(from: reminder.resetsAt, through: seenAt).contains { settings.isQuiet(at: $0) }
    }

    static func fellBelowThreshold(_ reminder: FallbackReminder, snapshot: UsageSnapshot, settings: AlertSettings) -> Bool {
        guard snapshot.generatedAt >= reminder.observedAt,
              let usage = snapshot.providers.first(where: { $0.provider == reminder.provider && $0.error == nil }),
              let window = AlertRules.sessionWindow(usage),
              let resetsAt = window.resetsAt,
              abs(resetsAt.timeIntervalSince(reminder.resetsAt)) < AlertRules.resetMinimumShift
        else { return false }
        return window.usedPercent < Double(settings.clamped().lowestSessionThreshold)
    }

    private static func minuteChecks(from start: Date, through end: Date) -> [Date] {
        var checks = [start]
        var boundary = Date(timeIntervalSince1970: (start.timeIntervalSince1970 / 60).rounded(.down) * 60 + 60)
        while boundary <= end {
            checks.append(boundary)
            boundary = boundary.addingTimeInterval(60)
        }
        checks.append(end)
        return checks
    }
}

public struct FallbackReminder: Sendable, Equatable {
    public let provider: String
    public let resetsAt: Date
    public let observedAt: Date
    public let fireDate: Date
    public let title: String
    public let body: String

    public init(provider: String, resetsAt: Date, observedAt: Date, fireDate: Date, title: String, body: String) {
        self.provider = provider
        self.resetsAt = resetsAt
        self.observedAt = observedAt
        self.fireDate = fireDate
        self.title = title
        self.body = body
    }

    public init?(userInfo: [AnyHashable: Any], fireDate: Date, title: String, body: String) {
        guard let provider = userInfo["provider"] as? String,
              let resetsAt = (userInfo["resetsAt"] as? String).flatMap(Self.parse),
              let observedAt = (userInfo["observedAt"] as? String).flatMap(Self.parse)
        else { return nil }
        self.init(provider: provider, resetsAt: resetsAt, observedAt: observedAt, fireDate: fireDate, title: title, body: body)
    }

    public var identifier: String {
        SessionResetFallback.identifierPrefix + provider
    }

    public var userInfo: [String: String] {
        [
            "provider": provider,
            "resetsAt": resetsAt.formatted(Self.fractional),
            "observedAt": observedAt.formatted(Self.fractional),
        ]
    }

    private static let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    private static func parse(_ string: String) -> Date? {
        (try? fractional.parse(string)) ?? (try? Date.ISO8601FormatStyle().parse(string))
    }
}
