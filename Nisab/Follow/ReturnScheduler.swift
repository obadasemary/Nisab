import Foundation
import NisabCore
import os

@MainActor
final class ReturnScheduler {
    private static let logger = Logger(subsystem: "com.SamuraiStudios.Nisab", category: "follow")

    var timing = ReturnTiming.afterAlertLevel

    private let center: any ReturnNotificationCenter
    private let repository: SnapshotRepository
    private let follow: FollowController
    private let defaults: UserDefaults
    private let settings: () -> AlertSettings?
    private let isAllowed: () async -> Bool
    private let now: () -> Date
    private let queue = SerialQueue()
    private weak var reminders: ResetFallbackScheduler?
    private var readings: [String: FollowReading] = [:]
    private var arrived: UsageSnapshot?

    init(center: any ReturnNotificationCenter, session: AppSession, defaults: UserDefaults, now: @escaping () -> Date = Date.init) {
        self.center = center
        self.defaults = defaults
        self.now = now
        repository = session.repository
        follow = session.follow
        settings = { [alerts = session.alerts] in alerts.hasKnownSettings ? alerts.settings : AlertSettingsMirror.read(from: defaults) }
        isAllowed = { [permission = session.permission] in await permission.isGrantedNow() }
    }

    func connect() {
        let nextAnswer = repository.onFetched
        repository.onFetched = { [weak self] outcome, snapshot in
            self?.keep(snapshot)
            await nextAnswer?(outcome, snapshot)
            await self?.settle(outcome)
        }
        let nextFollowing = follow.onFollowing
        follow.onFollowing = { [weak self] isFollowing in
            await nextFollowing?(isFollowing)
            await self?.plan()
        }
        follow.onStop = { [weak self] forgets in await self?.stop(forgets: forgets) }
        follow.hasReturns = { [weak self] in self?.saved.pending.isEmpty == false }
    }

    func link(_ reminders: ResetFallbackScheduler) {
        self.reminders = reminders
        reminders.queue = queue
    }

    func plan() async {
        guard await queue.run({ await self.performPlan() }) else { return }
        await restoreReminders()
    }

    private func stop(forgets: Bool) async {
        readings = [:]
        if forgets { arrived = nil }
        await queue.run { await self.performStop(forgets: forgets) }
        if !forgets { await restoreReminders() }
    }

    private var saved: AnnouncedReturns { AnnouncedReturns.load(from: defaults) }

    private func keep(_ snapshot: UsageSnapshot?) {
        guard let snapshot else { return }
        arrived = snapshot
        for (provider, reading) in snapshot.followReadings
        where ReadingOrder.accepts(reading.observedAt, over: readings[provider]?.observedAt, now: now()) {
            readings[provider] = reading
        }
    }

    private func settle(_ outcome: SnapshotRepository.FetchOutcome) async {
        guard !follow.isFollowed else { return }
        if outcome == .readings {
            await plan()
            if follow.hasReturns() { await follow.checkAccount() }
        } else if follow.hasReturns() {
            await stop(forgets: false)
        }
    }

    private func restoreReminders() async {
        guard let reminders, let settings = settings() else { return }
        await reminders.reconcile(snapshot: arrived ?? repository.snapshot, settings: settings)
    }
}

private extension ReturnScheduler {
    struct Target {
        let item: PlannedReturn
        let observedAt: Date
    }

    func performStop(forgets: Bool) async {
        var saved = saved
        let cancelled = saved.cancelAll(now: now())
        (forgets ? AnnouncedReturns() : saved).save(to: defaults)
        let requests = await center.pendingReturns()
        await center.remove(identifiers: Array(Set(cancelled + requests.map(\.item.identifier))))
    }

    func performPlan() async -> Bool {
        let isAllowed = await isAllowed()
        let requests = await center.pendingReturns()
        let now = now()
        let settings = settings()
        let choice = follow.announcedChoice
        let earlier = saved
        var saved = earlier
        saved.settle(now: now)
        let targets = (choice?.providers ?? saved.pending.map(\.item.provider)).compactMap { provider in
            isAllowed ? target(for: provider, saved: saved, settings: settings, isFollowing: choice != nil, now: now) : nil
        }
        saved.block(blocked(for: choice, saved: saved, now: now))
        let kept = Set(targets.map(\.item))
        for entry in saved.pending where !kept.contains(entry.item) {
            saved.cancel(entry.item, now: now)
        }
        if saved != earlier { saved.save(to: defaults) }
        let wanted = Set(targets.map(\.item.identifier))
        let unwanted = Set((earlier.pending.map(\.item) + requests.map(\.item)).filter { $0.resetsAt > now }.map(\.identifier)).subtracting(wanted)
        if !unwanted.isEmpty { await center.remove(identifiers: unwanted.sorted()) }

        var refusals = 0
        for target in targets where await !announce(target, requests: requests, saved: &saved) {
            refusals += 1
        }
        let hasChanged = saved.covered != earlier.covered
        if hasChanged || refusals > 0 {
            Self.logger.notice(
                "returns: \(saved.pending.count, privacy: .public) planned, \(unwanted.count, privacy: .public) removed, \(refusals, privacy: .public) refused"
            )
        }
        return hasChanged || refusals > 0
    }

    func announce(_ target: Target, requests: [ReturnRequest], saved: inout AnnouncedReturns) async -> Bool {
        let earlier = saved
        let request = ReturnRequest(target.item)
        if !requests.contains(request) || !saved.pending.contains(where: { $0.item == target.item }) {
            do {
                try await center.add(request)
            } catch {
                Self.logger.error("Could not schedule the return: \(error.localizedDescription, privacy: .public)")
                saved.cancel(target.item, now: now())
                saved.save(to: defaults)
                await center.remove(identifiers: [target.item.identifier])
                return false
            }
        }
        saved.accept(target.item, observedAt: target.observedAt)
        if saved != earlier { saved.save(to: defaults) }
        return true
    }

    func target(for provider: String, saved: AnnouncedReturns, settings: AlertSettings?, isFollowing: Bool, now: Date) -> Target? {
        let current = saved.pending.first { $0.item.provider == provider }
        let kept = current.map { Target(item: $0.item, observedAt: $0.observedAt) }
        guard let settings else { return kept }
        if let current, !ReturnPlan.allows(current.item, settings: settings) || reminders?.knowsReset(of: current.item) == true { return nil }
        guard let reading = readings[provider],
              reading.observedAt == current?.observedAt || ReadingOrder.accepts(reading.observedAt, over: current?.observedAt, now: now)
        else { return kept }
        let planned = ReturnPlan.returns(
            choice: FollowChoice([provider]), readings: readings, settings: settings, timing: timing, now: now
        ).first
        guard let planned else {
            guard let current, let resetsAt = ReturnPlan.resetsAt(reading), resetsAt <= now, current.item.isSameMoment(as: resetsAt) else { return nil }
            return kept
        }
        guard isFollowing || current?.item.isSameSession(as: planned.resetsAt) == true, !saved.hasPassed(planned),
              reminders?.knowsReset(of: planned) != true
        else { return nil }
        return Target(item: planned, observedAt: reading.observedAt)
    }

    func blocked(for choice: FollowChoice?, saved: AnnouncedReturns, now: Date) -> [PlannedReturn] {
        let scope = choice ?? FollowChoice(saved.blocked.map(\.provider))
        let current = ReturnPlan.blocked(choice: scope, readings: readings, now: now).filter { item in
            choice != nil || saved.blocked.contains { $0.provider == item.provider && $0.isSameSession(as: item.resetsAt) }
        }
        let earlier = saved.blocked.filter { item in
            guard scope.providers.contains(item.provider) else { return false }
            guard let resetsAt = readings[item.provider].flatMap(ReturnPlan.resetsAt), resetsAt > now else { return true }
            return !item.isSameSession(as: resetsAt)
        }
        return earlier + current
    }
}
