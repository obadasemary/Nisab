import Foundation
import NisabCore
import os
import UserNotifications

protocol FallbackNotificationCenter: Sendable {
    func pendingReminders() async -> [FallbackReminder]
    func add(_ reminder: FallbackReminder) async throws
    func remove(identifiers: [String]) async
}

struct SystemFallbackCenter: FallbackNotificationCenter {
    func pendingReminders() async -> [FallbackReminder] {
        let requests = await UNUserNotificationCenter.current().pendingNotificationRequests()
        return requests.compactMap { request in
            guard request.identifier.hasPrefix(SessionResetFallback.identifierPrefix),
                  let parsed = FallbackReminder(
                      userInfo: request.content.userInfo,
                      fireDate: .distantFuture,
                      title: request.content.title,
                      body: request.content.body
                  )
            else { return nil }
            return FallbackReminder(
                provider: parsed.provider,
                resetsAt: parsed.resetsAt,
                observedAt: parsed.observedAt,
                fireDate: parsed.resetsAt.addingTimeInterval(SessionResetFallback.fireDelay),
                title: parsed.title,
                body: parsed.body
            )
        }
    }

    func add(_ reminder: FallbackReminder) async throws {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.body
        content.sound = .default
        content.userInfo = reminder.userInfo
        content.threadIdentifier = reminder.provider
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, reminder.fireDate.timeIntervalSinceNow), repeats: false)
        try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: reminder.identifier, content: content, trigger: trigger))
    }

    func remove(identifiers: [String]) async {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
    }
}

@MainActor
final class ResetFallbackScheduler {
    private static let logger = Logger(subsystem: "com.SamuraiStudios.Nisab", category: "push")
    private static let plausibleSpan: TimeInterval = 86_400
    static let evidenceKey = "resetFallbackEvidence"
    private static let forgottenAtKey = "resetFallbackForgottenAt"

    private let center: any FallbackNotificationCenter
    private let defaults: UserDefaults?
    private let now: @Sendable () -> Date
    private var evidence: FallbackEvidence
    private var forgottenAt: Date?
    var queue = SerialQueue()
    private var generation = 0

    init(center: any FallbackNotificationCenter, defaults: UserDefaults? = nil, now: @escaping @Sendable () -> Date = Date.init) {
        self.center = center
        self.defaults = defaults
        self.now = now
        let stored = defaults?.data(forKey: Self.evidenceKey).flatMap { try? JSONDecoder().decode(FallbackEvidence.self, from: $0) }
        evidence = (stored ?? FallbackEvidence()).pruned(now: now())
        forgottenAt = defaults?.object(forKey: Self.forgottenAtKey) as? Date
    }

    func reconcile(snapshot: UsageSnapshot?, settings: AlertSettings) async {
        await serialized { scheduler in
            await scheduler.performReconcile(snapshot: snapshot, settings: settings)
        }
    }

    func reconcile(snapshot: UsageSnapshot?, alerts: AlertsRepository) async {
        let startGeneration = generation
        await cancel(forAlerts: alerts.days.flatMap(\.events))
        guard generation == startGeneration, alerts.hasKnownSettings else { return }
        await reconcile(snapshot: snapshot, settings: alerts.settings)
    }

    func handle(_ push: AlertPush, settings: AlertSettings, primaryLabel: String?) async {
        switch push.kind {
        case .sessionReset:
            guard let key = Self.alertKey(push) else { return }
            let seenAt = now()
            updateEvidence { $0.recordReset(key: key, at: seenAt) }
            await serialized { scheduler in
                await scheduler.removeReminders(cancelledBy: [(key: key, provider: push.provider)])
            }
        case .sessionThreshold:
            guard let key = Self.alertKey(push), AlertKey.isMainSession(key, provider: push.provider) else { return }
            await serialized { scheduler in
                await scheduler.schedule(from: push, settings: settings, primaryLabel: primaryLabel)
            }
        default:
            return
        }
    }

    func forget() async {
        generation += 1
        await serialized { scheduler in
            await scheduler.center.remove(identifiers: await scheduler.center.pendingReminders().map(\.identifier))
            scheduler.evidence = FallbackEvidence()
            scheduler.defaults?.removeObject(forKey: Self.evidenceKey)
            let forgottenAt = scheduler.now()
            scheduler.forgottenAt = forgottenAt
            scheduler.defaults?.set(forgottenAt, forKey: Self.forgottenAtKey)
        }
    }

    func knowsReset(of item: PlannedReturn) -> Bool {
        let keys = AlertKey.lookupKeys(
            provider: item.provider, window: AlertRules.mainSessionID, rule: .sessionReset, threshold: nil, resetsAt: item.resetsAt
        )
        return !evidence.knownResetKeys.isDisjoint(with: keys)
    }

    private func isCovered(_ reminder: FallbackReminder) -> Bool {
        AnnouncedReturns.load(from: defaults).covers(provider: reminder.provider, resetsAt: reminder.resetsAt)
    }

    private static func alertKey(_ push: AlertPush) -> String? {
        let prefix = CloudRecords.Alert.prefix
        guard push.recordName.hasPrefix(prefix) else { return nil }
        return String(push.recordName.dropFirst(prefix.count))
    }

    func handle(_ push: AlertPush, from alerts: AlertsRepository, primaryLabel: String?) async {
        guard push.kind == .sessionReset || alerts.hasKnownSettings else { return }
        await handle(push, settings: alerts.settings, primaryLabel: primaryLabel)
    }

    func cancel(forAlerts events: [AlertEvent]) async {
        let resetEvents = events.filter { $0.kind == .sessionReset }
        let resets = resetEvents.map { (key: $0.key, provider: $0.provider) }
        guard !resets.isEmpty else { return }
        updateEvidence { evidence in
            for event in resetEvents {
                evidence.recordReset(key: event.key, at: event.firedAt)
            }
        }
        await serialized { scheduler in
            await scheduler.removeReminders(cancelledBy: resets)
        }
    }

    private func serialized(_ operation: @escaping @MainActor @Sendable (ResetFallbackScheduler) async -> Void) async {
        await queue.run { await operation(self) }
    }

    private func updateEvidence(_ change: (inout FallbackEvidence) -> Void) {
        change(&evidence)
        evidence = evidence.pruned(now: now())
        guard let defaults, let data = try? JSONEncoder().encode(evidence) else { return }
        defaults.set(data, forKey: Self.evidenceKey)
    }

    private func performReconcile(snapshot: UsageSnapshot?, settings: AlertSettings) async {
        if let snapshot {
            updateEvidence { $0.record(snapshot) }
        }
        let pending = await center.pendingReminders()
        let returns = AnnouncedReturns.load(from: defaults)
        let plan = SessionResetFallback.reconcile(
            pending: pending,
            restored: reminders(for: returns, snapshot: snapshot, settings: settings),
            snapshot: snapshot,
            settings: settings,
            now: now(),
            resetAlertKeys: evidence.knownResetKeys,
            isCovered: returns.covers
        )
        if !plan.remove.isEmpty {
            await center.remove(identifiers: plan.remove)
        }
        for reminder in plan.add {
            await add(reminder)
        }
    }

    private func reminders(for returns: AnnouncedReturns, snapshot: UsageSnapshot?, settings: AlertSettings) -> [FallbackReminder] {
        let now = now()
        return returns.cancelled.filter { $0.item.resetsAt > now }.compactMap { entry in
            let usage = snapshot?.providers.first { $0.provider == entry.item.provider }
            return SessionResetFallback.reminder(
                provider: entry.item.provider,
                windowMinutes: nil,
                resetsAt: entry.item.resetsAt,
                observedAt: entry.observedAt,
                primaryLabel: usage?.primaryLabel ?? ProviderUsage.defaultPrimaryLabel,
                settings: settings,
                now: now
            )
        }.filter { !evidence.contradicts($0, settings: settings) }
    }

    private func schedule(from push: AlertPush, settings: AlertSettings, primaryLabel: String?) async {
        let now = now()
        let observedAt = push.firedAt ?? now
        if let forgottenAt, observedAt <= forgottenAt { return }
        guard let resetsAt = push.windowResetsAt,
              abs(observedAt.timeIntervalSince(now)) <= Self.plausibleSpan,
              abs(resetsAt.timeIntervalSince(observedAt)) <= Self.plausibleSpan,
              let threshold = push.threshold,
              threshold >= Double(settings.clamped().lowestSessionThreshold),
              let reminder = SessionResetFallback.reminder(
                  provider: push.provider,
                  windowMinutes: nil,
                  resetsAt: resetsAt,
                  observedAt: observedAt,
                  primaryLabel: primaryLabel ?? ProviderUsage.defaultPrimaryLabel,
                  settings: settings,
                  now: now
              )
        else { return }
        guard !evidence.contradicts(reminder, settings: settings), !isCovered(reminder) else { return }
        let current = await center.pendingReminders()
            .filter { $0.provider == push.provider }
            .max { $0.observedAt < $1.observedAt }
        guard SessionResetFallback.accept(reminder, over: current) else { return }
        await add(reminder)
    }

    private func add(_ reminder: FallbackReminder) async {
        guard !isCancelledByKnownReset(reminder) else { return }
        do {
            try await center.add(reminder)
        } catch {
            Self.logger.error("Could not schedule the session reset fallback: \(error.localizedDescription, privacy: .public)")
            return
        }
        if isCancelledByKnownReset(reminder) {
            await center.remove(identifiers: [reminder.identifier])
        }
    }

    private func isCancelledByKnownReset(_ reminder: FallbackReminder) -> Bool {
        evidence.cancels(reminder)
    }

    private func removeReminders(cancelledBy resets: [(key: String, provider: String)]) async {
        let identifiers = await center.pendingReminders()
            .filter { reminder in resets.contains { SessionResetFallback.cancels(reminder, alertKey: $0.key, provider: $0.provider) } }
            .map(\.identifier)
        guard !identifiers.isEmpty else { return }
        await center.remove(identifiers: Array(Set(identifiers)))
    }
}
