import Foundation
import os

@MainActor
protocol RefreshTask: AnyObject {
    var onExpiration: (@MainActor () -> Void)? { get set }
    func complete(success: Bool)
}

@MainActor
protocol RefreshScheduler {
    func register(_ handler: @escaping @MainActor (any RefreshTask) -> Void) -> Bool
    func submit(earliest: Date) throws
    func cancel()
}

@MainActor
final class FollowRefresh {
    static let interval: TimeInterval = 900

    private static let key = "follow.refreshPlanned"
    private nonisolated static let logger = Logger(subsystem: "com.SamuraiStudios.Nisab", category: "follow")

    var work: (@MainActor () async -> Void)?

    private let scheduler: any RefreshScheduler
    private let follow: FollowController
    private let defaults: UserDefaults
    private let now: () -> Date
    private let log: (String) -> Void
    private let plannedBeforeLaunch: Date?
    private var hasRegistered = false

    init(
        scheduler: any RefreshScheduler, follow: FollowController, defaults: UserDefaults, now: @escaping () -> Date = Date.init,
        log: @escaping (String) -> Void = FollowRefresh.log
    ) {
        self.scheduler = scheduler
        self.follow = follow
        self.defaults = defaults
        self.now = now
        self.log = log
        plannedBeforeLaunch = defaults.object(forKey: Self.key) as? Date
    }

    func connect() {
        let next = follow.onFollowing
        follow.onFollowing = { [weak self] isFollowing in
            self?.followingChanged(to: isFollowing)
            await next?(isFollowing)
        }
    }

    func register() {
        guard !hasRegistered else { return }
        hasRegistered = true
        if !scheduler.register({ [weak self] in self?.run($0) }) {
            Self.logger.error("Could not register the background refresh")
        }
    }

    static func line(planned: Date?, started: Date, ended: Date, result: FollowController.AlertResult, hasExpired: Bool) -> String {
        let planned = planned?.formatted(.iso8601) ?? "unknown"
        let seconds = String(format: "%.1f", ended.timeIntervalSince(started))
        return "background refresh: planned \(planned), started \(started.formatted(.iso8601)), activity \(result.rawValue), took \(seconds) s"
            + (hasExpired ? ", out of time" : "")
    }

    nonisolated static func log(_ line: String) {
        logger.notice("\(line, privacy: .public)")
    }

    private var planned: Date? { defaults.object(forKey: Self.key) as? Date }

    private func followingChanged(to isFollowing: Bool) {
        guard isFollowing else {
            scheduler.cancel()
            defaults.removeObject(forKey: Self.key)
            return
        }
        if let planned, planned > now() { return }
        submit()
    }

    private func submit() {
        guard follow.isFollowed else { return }
        let earliest = now() + Self.interval
        do {
            try scheduler.submit(earliest: earliest)
            defaults.set(earliest, forKey: Self.key)
        } catch {
            defaults.removeObject(forKey: Self.key)
            Self.logger.error("Could not schedule the background refresh: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func run(_ task: any RefreshTask) {
        guard follow.isEnabled, let work else {
            task.complete(success: true)
            return
        }
        let started = now()
        let planned = [planned, plannedBeforeLaunch].compactMap(\.self).filter { $0 <= started }.max()
        let progress = follow.progress
        defaults.removeObject(forKey: Self.key)
        var hasEnded = false

        func end(hasExpired: Bool) {
            guard !hasEnded else { return }
            hasEnded = true
            if hasExpired, self.planned == nil { submit() }
            let result = follow.alertResult(since: progress)
            log(Self.line(planned: planned, started: started, ended: now(), result: result, hasExpired: hasExpired))
            task.onExpiration = nil
            task.complete(success: !hasExpired && result != .failed)
        }

        let running = Task {
            if await follow.isRunning(), !Task.isCancelled {
                await work()
            }
            end(hasExpired: false)
        }
        task.onExpiration = {
            running.cancel()
            end(hasExpired: true)
        }
    }
}
