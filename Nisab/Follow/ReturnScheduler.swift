import Foundation
import NisabCore
import os
import UIKit

@MainActor
final class ReturnScheduler {
    private static let logger = Logger(subsystem: "com.SamuraiStudios.Nisab", category: "follow")

    private let center: any ReturnNotificationCenter
    private let activities: any ActivityClient
    private let sound: ReturnSound
    private let isActive: () -> Bool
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
    private var showsReturns = false

    init(
        center: any ReturnNotificationCenter, activities: any ActivityClient, session: AppSession, defaults: UserDefaults, sound: ReturnSound = .choice,
        isActive: @escaping () -> Bool = { UIApplication.shared.applicationState == .active }, now: @escaping () -> Date = Date.init
    ) {
        self.center = center
        self.activities = activities
        self.sound = sound
        self.isActive = isActive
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
        follow.hasReturns = { [weak self] in self.map { !$0.saved.pending.isEmpty || $0.showsReturns } ?? false }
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
            return
        }
        showsReturns = await !activities.scheduledReturns().isEmpty
        if follow.hasReturns() { await stop(forgets: false) }
    }

    private func restoreReminders() async {
        guard let reminders, let settings = settings() else { return }
        await reminders.reconcile(snapshot: arrived ?? repository.snapshot, settings: settings)
    }
}

private extension ReturnScheduler {
    static let activityTolerance: TimeInterval = 60

    struct Target {
        let item: PlannedReturn
        let observedAt: Date
    }

    struct Round {
        let requests: [ReturnRequest]
        let targets: [Target]
        let isFollowing: Bool
        let isAllowed: Bool
        let settings: AlertSettings?
        let following: FollowSettings
        let sound: ReturnSound
        let relevance: Double
        var saved: AnnouncedReturns
        var activities: [ReturnActivity] = []
        var refusals = 0
        var needsReminder = false
    }

    func performStop(forgets: Bool) async {
        var saved = saved
        let cancelled = saved.cancelAll(now: now())
        (forgets ? AnnouncedReturns() : saved).save(to: defaults)
        let requests = await center.pendingReturns()
        await center.remove(identifiers: Array(Set(cancelled + requests.map(\.item.identifier))))
        for activity in await activities.scheduledReturns() {
            await activities.endReturn(activity.id)
        }
        showsReturns = false
    }

    func performPlan() async -> Bool {
        let isAllowed = await isAllowed()
        let requests = await center.pendingReturns()
        let now = now()
        let settings = settings()
        let choice = follow.announcedChoice
        let following = follow.settings
        let isActivityOnly = following.announce == .liveActivity
        let earlier = saved
        var saved = earlier
        saved.settle(now: now)
        let targets = (choice?.providers ?? saved.pending.map(\.item.provider)).compactMap { provider in
            isAllowed || isActivityOnly
                ? target(for: provider, saved: saved, settings: settings, timing: following.timing, isFollowing: choice != nil, now: now) : nil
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

        var round = Round(
            requests: requests, targets: targets.enumerated().sorted { ($0.element.item.resetsAt, $0.offset) < ($1.element.item.resetsAt, $1.offset) }.map(\.element),
            isFollowing: choice != nil, isAllowed: isAllowed, settings: settings, following: following, sound: isActivityOnly ? .activity : sound,
            relevance: (choice?.providers.count ?? 1) > 1 ? 25 : 100, saved: saved
        )
        await endFinishedActivities(in: &round)
        for target in round.targets {
            await announce(target, in: &round)
        }
        showsReturns = !round.activities.isEmpty
        let hasChanged = round.saved.covered != earlier.covered
        if hasChanged || round.refusals > 0 {
            Self.logger.notice(
                """
                returns: \(round.saved.pending.count, privacy: .public) planned, \(unwanted.count, privacy: .public) removed, \
                \(round.refusals, privacy: .public) refused, \(round.activities.count, privacy: .public) activities
                """
            )
        }
        return hasChanged || round.refusals > 0 || round.needsReminder
    }

    func announce(_ target: Target, in round: inout Round) async {
        switch round.following.announce {
        case .notification:
            if await addNotification(for: target, in: &round) { await endActivities(for: target, in: &round) }
        case .both:
            if await addNotification(for: target, in: &round) { await showActivity(for: target, in: &round) }
        case .liveActivity:
            await announceWithActivityOnly(target, in: &round)
        }
    }

    func addNotification(for target: Target, in round: inout Round) async -> Bool {
        let earlier = round.saved
        let request = ReturnRequest(target.item, hasSound: round.following.announce == .notification || activity(for: target, in: round)?.hasSound != true)
        if !round.requests.contains(request) || !round.saved.pending.contains(where: { $0.item == target.item }) {
            do {
                try await center.add(request)
            } catch {
                Self.logger.error("Could not schedule the return: \(error.localizedDescription, privacy: .public)")
                round.refusals += 1
                round.saved.cancel(target.item, now: now())
                round.saved.save(to: defaults)
                await center.remove(identifiers: [target.item.identifier])
                await endActivities(for: target, in: &round)
                return false
            }
        }
        round.saved.accept(target.item, observedAt: target.observedAt)
        if round.saved != earlier { round.saved.save(to: defaults) }
        return true
    }

    func announceWithActivityOnly(_ target: Target, in round: inout Round) async {
        if activities.isAllowed, let kept = activity(for: target, in: round) {
            await endActivities(for: target, except: kept, in: &round)
            return await acceptActivity(for: target, in: &round)
        }
        if !round.requests.contains(where: { $0.item == target.item && $0.hasSound }) { cancel(target.item, in: &round) }
        let hadActivity = await endActivities(for: target, in: &round)
        if isActive(), target.item.resetsAt > now(), round.isFollowing || hadActivity {
            if await schedule(target.item, in: &round) { return await acceptActivity(for: target, in: &round) }
            round.refusals += 1
        }
        if round.isAllowed, !hasNormalAlert(target, in: round) {
            _ = await addNotification(for: target, in: &round)
            return
        }
        cancel(target.item, in: &round)
        round.needsReminder = true
        await removeNotification(for: target, in: round)
    }

    func acceptActivity(for target: Target, in round: inout Round) async {
        let earlier = round.saved
        round.saved.accept(target.item, observedAt: target.observedAt)
        if round.saved != earlier { round.saved.save(to: defaults) }
        await removeNotification(for: target, in: round)
    }

    func cancel(_ item: PlannedReturn, in round: inout Round) {
        let earlier = round.saved
        round.saved.cancel(item, now: now())
        if round.saved != earlier { round.saved.save(to: defaults) }
    }

    func removeNotification(for target: Target, in round: Round) async {
        guard round.requests.contains(where: { $0.item.provider == target.item.provider }) else { return }
        await center.remove(identifiers: [target.item.identifier])
    }

    func hasNormalAlert(_ target: Target, in round: Round) -> Bool {
        guard round.following.timing == .everyReset else { return true }
        let provider = target.item.provider
        guard let settings = round.settings, let snapshot = arrived ?? repository.snapshot,
              let reading = readings[provider] ?? snapshot.followReadings[provider]
        else { return false }
        return !ReturnPlan.returns(
            choice: FollowChoice([provider]), readings: [provider: reading], settings: settings, timing: .afterAlertLevel, now: now()
        ).isEmpty
    }

    func target(for provider: String, saved: AnnouncedReturns, settings: AlertSettings?, timing: ReturnTiming, isFollowing: Bool, now: Date) -> Target? {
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

private extension ReturnScheduler {
    func activity(for target: Target, in round: Round) -> ReturnActivity? {
        let matching = round.activities.filter { activity in
            activity.item.provider == target.item.provider && activity.isWithin(Self.activityTolerance, of: target.item)
                && (round.following.announce != .liveActivity || activity.hasSound)
        }
        guard isActive(), let first = matching.first, first.item.resetsAt > now() else { return matching.first }
        return matching.first { $0.hasSound == (round.sound == .activity) && (!round.isFollowing || $0.relevance == round.relevance) }
    }

    func endFinishedActivities(in round: inout Round) async {
        let now = now()
        let providers = Set(round.targets.map(\.item.provider))
        for activity in await activities.scheduledReturns() {
            let isShown = activity.item.resetsAt <= now
            let isFinished = isShown ? isOver(activity.item, saved: round.saved, now: now)
                : !round.saved.hasPassed(activity.item) && !providers.contains(activity.item.provider)
            if activity.hasEnded || isFinished {
                await activities.endReturn(activity.id)
            } else {
                round.activities.append(activity)
            }
        }
    }

    func isOver(_ item: PlannedReturn, saved: AnnouncedReturns, now: Date) -> Bool {
        if now >= item.resetsAt.addingTimeInterval(ReturnAttributes.lateAfter), isActive() { return true }
        if now < item.resetsAt.addingTimeInterval(AnnouncedReturns.retention), !saved.covers(provider: item.provider, resetsAt: item.resetsAt) { return true }
        if reminders?.knowsReset(of: item) == true { return true }
        guard let reading = readings[item.provider], reading.observedAt >= item.resetsAt else { return false }
        guard let next = ReturnPlan.resetsAt(reading) else { return true }
        return next > item.resetsAt && !item.isSameMoment(as: next)
    }

    func showActivity(for target: Target, in round: inout Round) async {
        let kept = activity(for: target, in: round)
        let hadActivity = await endActivities(for: target, except: kept, in: &round)
        guard kept == nil, isActive(), target.item.resetsAt > now(), round.isFollowing || hadActivity else { return }
        guard await schedule(target.item, in: &round), round.sound == .activity else { return }
        do {
            try await center.add(ReturnRequest(target.item, hasSound: false))
        } catch {
            await endActivities(for: target, in: &round)
        }
    }

    func schedule(_ item: PlannedReturn, in round: inout Round) async -> Bool {
        var canMakeRoom = true
        while true {
            do {
                round.activities.append(try await activities.scheduleReturn(item, relevance: round.relevance, hasSound: round.sound == .activity))
                return true
            } catch {
                if error is ActivityLimitReached, canMakeRoom, await endLastActivity(after: item, in: &round) {
                    canMakeRoom = false
                    continue
                }
                Self.logger.notice("No activity for a return: \(error.localizedDescription, privacy: .public)")
                return false
            }
        }
    }

    func endLastActivity(after item: PlannedReturn, in round: inout Round) async -> Bool {
        guard let last = round.activities.filter({ $0.item.resetsAt > item.resetsAt }).max(by: { $0.item.resetsAt < $1.item.resetsAt }),
              let target = round.targets.first(where: { $0.item.provider == last.item.provider && $0.item.resetsAt > item.resetsAt })
        else { return false }
        if round.following.announce == .liveActivity {
            cancel(target.item, in: &round)
        } else if last.hasSound {
            guard (try? await center.add(ReturnRequest(target.item))) != nil else { return false }
        }
        await endActivities(for: target, in: &round)
        return true
    }

    @discardableResult
    func endActivities(for target: Target, except kept: ReturnActivity? = nil, in round: inout Round) async -> Bool {
        let now = now()
        let ended = round.activities.filter { activity in
            activity.item.provider == target.item.provider && activity.item.resetsAt > now && activity.id != kept?.id && !round.saved.hasPassed(activity.item)
        }
        for activity in ended { await activities.endReturn(activity.id) }
        round.activities.removeAll { activity in ended.contains { $0.id == activity.id } }
        return !ended.isEmpty
    }
}

private extension ReturnActivity {
    func isWithin(_ tolerance: TimeInterval, of other: PlannedReturn) -> Bool {
        abs(item.resetsAt.timeIntervalSince(other.resetsAt)) <= tolerance
    }
}
