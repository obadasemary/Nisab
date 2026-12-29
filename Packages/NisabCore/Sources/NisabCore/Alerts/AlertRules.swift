import Foundation

public struct SessionObservation: Sendable, Equatable, Codable {
    public var usedPercent: Double
    public var resetsAt: Date
    public var windowMinutes: Int?
    public var observedAt: Date

    public init(usedPercent: Double, resetsAt: Date, windowMinutes: Int?, observedAt: Date) {
        self.usedPercent = usedPercent
        self.resetsAt = resetsAt
        self.windowMinutes = windowMinutes
        self.observedAt = observedAt
    }
}

public struct AlertCandidate: Sendable, Equatable {
    public let event: AlertEvent
    public let lookupKeys: [String]
    public let notifies: Bool

    public init(event: AlertEvent, lookupKeys: [String], notifies: Bool) {
        self.event = event
        self.lookupKeys = lookupKeys
        self.notifies = notifies
    }
}

public enum AlertRules {
    public static let mainSessionID = "session"
    public static let sessionWindowLimitMinutes = 1440
    public static let defaultSessionMinutes = 300
    public static let resetMinimumShift: TimeInterval = 3600
    public static let lateResetTolerance: TimeInterval = 15 * 60

    public static func evaluate(
        _ snapshot: UsageSnapshot,
        previous: [String: SessionObservation],
        settings: AlertSettings
    ) -> [AlertCandidate] {
        let settings = settings.clamped()
        guard !settings.isQuiet(at: snapshot.generatedAt) else { return [] }
        return snapshot.providers.flatMap { usage -> [AlertCandidate] in
            guard usage.error == nil, settings.isEnabled(provider: usage.provider) else { return [] }
            let context = Context(usage: usage, settings: settings, now: snapshot.generatedAt)
            return weeklyWindows(usage, now: snapshot.generatedAt).flatMap { weeklyCandidates($0, context) }
                + sessionWindows(usage).flatMap { session in
                    thresholdCandidates(session, context)
                        + resetCandidates(session, context, previous: previous[session.observationKey(provider: usage.provider)])
                }
        }
    }

    static func canAlert(_ usage: ProviderUsage, settings: AlertSettings) -> Bool {
        guard settings.isEnabled(provider: usage.provider) else { return false }
        guard usage.error == nil else { return settings.alertsOnSessions || settings.alertsOnLongWindows }
        return (settings.alertsOnSessions && !sessionWindows(usage).isEmpty)
            || (settings.alertsOnLongWindows && !weeklyWindows(usage, now: .distantPast).isEmpty)
    }

    public static func observations(in snapshot: UsageSnapshot) -> [String: SessionObservation] {
        var result: [String: SessionObservation] = [:]
        for usage in snapshot.providers where usage.error == nil {
            for session in sessionWindows(usage) {
                guard let resetsAt = session.window.resetsAt else { continue }
                result[session.observationKey(provider: usage.provider)] = SessionObservation(
                    usedPercent: session.window.usedPercent,
                    resetsAt: resetsAt,
                    windowMinutes: session.window.windowMinutes,
                    observedAt: snapshot.generatedAt
                )
            }
        }
        return result
    }

    private struct Context {
        let usage: ProviderUsage
        let settings: AlertSettings
        let now: Date

        func event(
            key: String, kind: AlertRule, threshold: Int, windowName: String, fact: AlertMessage.Fact, windowResetsAt: Date
        ) -> AlertEvent {
            let message = AlertMessage(provider: usage.provider, windowName: windowName, fact: fact)
            return AlertEvent(
                key: key,
                firedAt: now,
                provider: usage.provider,
                kind: kind,
                threshold: Double(threshold),
                title: message.wireTitle,
                body: message.wireBody,
                windowResetsAt: windowResetsAt
            )
        }
    }

    private struct WeeklyWindow {
        let id: String
        let name: String
        let window: RateWindow
        let pace: Pace?
    }

    private struct SessionWindow {
        let id: String
        let name: String
        let window: RateWindow

        func observationKey(provider: String) -> String {
            id == mainSessionID ? provider : "\(provider).\(id)"
        }
    }

    static func isShort(_ window: RateWindow) -> Bool {
        window.windowMinutes.map { $0 <= sessionWindowLimitMinutes } ?? false
    }

    private static func sessionWindows(_ usage: ProviderUsage) -> [SessionWindow] {
        var windows: [SessionWindow] = []
        if let session = sessionWindow(usage) {
            windows.append(SessionWindow(id: mainSessionID, name: usage.primaryLabel.lowercased(), window: session))
        }
        if let secondary = usage.secondary, isShort(secondary), !usage.mainWindowsRepeatExtras {
            windows.append(SessionWindow(id: "secondary", name: usage.secondaryLabel.lowercased(), window: secondary))
        }
        windows += usage.extraRateWindows.filter { isShort($0.window) }.map {
            SessionWindow(id: $0.id, name: $0.title, window: $0.window)
        }
        return windows
    }

    static func sessionWindow(_ usage: ProviderUsage) -> RateWindow? {
        guard let primary = usage.primary, !usage.mainWindowsRepeatExtras else { return nil }
        if let minutes = primary.windowMinutes {
            return minutes <= sessionWindowLimitMinutes ? primary : nil
        }
        return usage.secondary == nil ? nil : primary
    }

    static func usedUpWeek(_ usage: ProviderUsage, session: RateWindow) -> RateWindow? {
        guard let week = usage.secondary, !isShort(week), week.usedPercent >= 100 else { return nil }
        if let weekResetsAt = week.resetsAt, let sessionResetsAt = session.resetsAt, weekResetsAt <= sessionResetsAt {
            return nil
        }
        return week
    }

    private static func weeklyWindows(_ usage: ProviderUsage, now: Date) -> [WeeklyWindow] {
        var windows: [WeeklyWindow] = []
        let readsMainWindows = !usage.mainWindowsRepeatExtras
        if readsMainWindows, let secondary = usage.secondary, !isShort(secondary) {
            windows.append(WeeklyWindow(id: "weekly", name: usage.secondaryLabel.lowercased(), window: secondary, pace: usage.secondaryPace))
        } else if readsMainWindows, let primary = usage.primary, sessionWindow(usage) == nil {
            windows.append(WeeklyWindow(id: "primary", name: usage.primaryLabel.lowercased(), window: primary, pace: usage.primaryPace))
        }
        windows += usage.extraRateWindows.filter { !isShort($0.window) }.map {
            WeeklyWindow(id: $0.id, name: $0.title, window: $0.window, pace: LocalPace.estimate($0.window, now: now))
        }
        return windows
    }

    private static func weeklyCandidates(_ weekly: WeeklyWindow, _ context: Context) -> [AlertCandidate] {
        guard let pace = weekly.pace, let resetsAt = weekly.window.resetsAt else { return [] }
        let settings = context.settings
        let provider = context.usage.provider
        var result: [AlertCandidate] = []

        if settings.weeklyDeficitEnabled, pace.deltaPercent >= settings.weeklyDeficitPoints {
            let eta = pace.willLastToReset ? nil : pace.etaSeconds.flatMap { $0 > 0 ? $0 : nil }
            let keys = AlertKey.lookupKeys(provider: provider, window: weekly.id, rule: .weeklyDeficit, threshold: nil, resetsAt: resetsAt)
            let event = context.event(
                key: keys[0],
                kind: .weeklyDeficit,
                threshold: settings.weeklyDeficitPoints,
                windowName: weekly.name,
                fact: .aheadOfPace(percent: pace.deltaPercent, runsOutIn: eta.map(AlertDuration.init(seconds:))),
                windowResetsAt: resetsAt
            )
            result.append(AlertCandidate(event: event, lookupKeys: keys, notifies: true))
        }

        if settings.runsOutEnabled, let eta = pace.etaSeconds, !pace.willLastToReset {
            let lead = Int(resetsAt.timeIntervalSince(context.now)) - eta
            if lead >= settings.runsOutLeadHours * 3600 {
                let keys = AlertKey.lookupKeys(provider: provider, window: weekly.id, rule: .weeklyRunsOut, threshold: nil, resetsAt: resetsAt)
                let event = context.event(
                    key: keys[0],
                    kind: .weeklyRunsOut,
                    threshold: settings.runsOutLeadHours,
                    windowName: weekly.name,
                    fact: eta == 0 ? .usedUp(resetsIn: .init(seconds: lead)) : .runsOutEarly(by: .init(seconds: lead)),
                    windowResetsAt: resetsAt
                )
                result.append(AlertCandidate(event: event, lookupKeys: keys, notifies: true))
            }
        }
        return result
    }

    private static func thresholdCandidates(_ session: SessionWindow, _ context: Context) -> [AlertCandidate] {
        guard let resetsAt = session.window.resetsAt else { return [] }
        let provider = context.usage.provider
        let crossed = context.settings.sessionThresholds.filter { session.window.usedPercent >= Double($0) }
        let highest = crossed.max()
        let remaining = Int(resetsAt.timeIntervalSince(context.now))
        return crossed.map { threshold in
            let covered = [threshold] + AlertSettings.sessionThresholdChoices.filter { $0 > threshold }
            let keys = covered.flatMap {
                AlertKey.lookupKeys(provider: provider, window: session.id, rule: .sessionThreshold, threshold: $0, resetsAt: resetsAt)
            }
            let event = context.event(
                key: keys[0],
                kind: .sessionThreshold,
                threshold: threshold,
                windowName: session.name,
                fact: .used(percent: threshold, resetsIn: remaining > 60 ? .init(seconds: remaining) : nil),
                windowResetsAt: resetsAt
            )
            return AlertCandidate(event: event, lookupKeys: keys, notifies: threshold == highest)
        }
    }

    private static func resetCandidates(_ session: SessionWindow, _ context: Context, previous: SessionObservation?) -> [AlertCandidate] {
        let settings = context.settings
        guard settings.sessionResetEnabled, let previous else { return [] }
        let minutes = session.window.windowMinutes ?? previous.windowMinutes
        let hasReset = session.window.resetsAt.map { $0.timeIntervalSince(previous.resetsAt) >= resetMinimumShift }
            ?? (context.now >= previous.resetsAt)
        let remaining = session.window.resetsAt?.timeIntervalSince(context.now) ?? TimeInterval((minutes ?? 0) * 60)
        let previousMinutes = previous.windowMinutes.flatMap { $0 > 0 ? $0 : nil } ?? defaultSessionMinutes
        guard previous.usedPercent >= Double(settings.lowestSessionThreshold),
              session.window.usedPercent < previous.usedPercent,
              hasReset,
              context.now.timeIntervalSince(previous.resetsAt) <= TimeInterval(previousMinutes * 60)
        else { return [] }
        let keys = AlertKey.lookupKeys(
            provider: context.usage.provider,
            window: session.id,
            rule: .sessionReset,
            threshold: nil,
            resetsAt: previous.resetsAt
        )
        let event = context.event(
            key: keys[0],
            kind: .sessionReset,
            threshold: settings.lowestSessionThreshold,
            windowName: session.name,
            fact: resetFact(minutes: minutes, remaining: remaining),
            windowResetsAt: previous.resetsAt
        )
        return [AlertCandidate(
            event: event,
            lookupKeys: keys,
            notifies: context.now.timeIntervalSince(previous.resetsAt) < SessionResetFallback.macNotifyWindow
        )]
    }

    static func resetFact(minutes: Int?, remaining: TimeInterval) -> AlertMessage.Fact {
        guard let minutes, minutes > 0 else { return .resetNewWindow }
        guard remaining >= TimeInterval(minutes * 60) - lateResetTolerance else {
            return .resetAvailable(.init(seconds: max(0, Int(remaining))))
        }
        return minutes % 60 == 0 ? .resetHours(minutes / 60) : .resetAvailable(.init(seconds: minutes * 60))
    }
}
