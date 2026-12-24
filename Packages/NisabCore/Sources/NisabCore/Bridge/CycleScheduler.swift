#if os(macOS)
import Foundation

public enum SchedulerTick: Sendable, Equatable {
    case busy
    case ran(usage: CycleReport, cost: CostCycleOutcome?)
}

public actor CycleScheduler {
    public static let costTolerance: TimeInterval = 60

    private let usage: CycleCoordinator
    private let cost: CostSyncEngine
    private let costInterval: TimeInterval
    private let costRetryInterval: TimeInterval
    private let maxCostRetries: Int
    private let now: @Sendable () -> Date
    private var isBusy = false
    private var lastRegularCost: Date?
    private var costRetries = 0
    private var retryPending = false
    private var exhaustedProviders: Set<String> = []

    public private(set) var lastCostAttempt: Date?

    public init(
        usage: CycleCoordinator,
        cost: CostSyncEngine,
        costInterval: TimeInterval = 3600,
        costRetryInterval: TimeInterval = 300,
        maxCostRetries: Int = 2,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.usage = usage
        self.cost = cost
        self.costInterval = costInterval
        self.costRetryInterval = costRetryInterval
        self.maxCostRetries = maxCostRetries
        self.now = now
    }

    public func tick(includingCost: Bool = false, onUsage: (@Sendable () async -> Void)? = nil) async -> SchedulerTick {
        if isBusy { return .busy }
        isBusy = true
        defer { isBusy = false }

        let current = now()
        let usageOutcome = await usage.run() ?? CycleReport(sync: .skippedBusy)
        await onUsage?()
        return .ran(usage: usageOutcome, cost: await runCostIfDue(at: current, force: includingCost))
    }

    private func runCostIfDue(at current: Date, force: Bool) async -> CostCycleOutcome? {
        let isRegular = force || Self.isDue(since: lastRegularCost, interval: costInterval, at: current)
        guard isRegular || (retryPending && Self.isDue(since: lastCostAttempt, interval: costRetryInterval, at: current)) else { return nil }
        lastCostAttempt = current
        if isRegular {
            lastRegularCost = current
            costRetries = 0
        } else {
            costRetries += 1
        }
        let outcome = await cost.runCycle()
        planRetry(after: outcome, skipped: Set(await cost.lastSkipped.map(\.provider)))
        return outcome
    }

    private func planRetry(after outcome: CostCycleOutcome, skipped: Set<String>) {
        retryPending = false
        if case .published(let providers) = outcome { exhaustedProviders.subtract(providers) }
        let retryable = skipped.subtracting(exhaustedProviders)
        guard !retryable.isEmpty else { return }
        if costRetries < maxCostRetries {
            retryPending = true
        } else {
            exhaustedProviders.formUnion(retryable)
        }
    }

    private static func isDue(since last: Date?, interval: TimeInterval, at current: Date) -> Bool {
        guard let last else { return true }
        return current.timeIntervalSince(last) >= interval - costTolerance
    }
}
#endif
