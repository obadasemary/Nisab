#if os(macOS)
import Foundation

public struct CycleReport: Sendable, Equatable {
    public let sync: CycleOutcome
    public let alerts: AlertOutcome?
    public let historyPrune: PruneOutcome?
    public let alertPrune: PruneOutcome?
    public let publishedAt: Date?

    public init(
        sync: CycleOutcome,
        alerts: AlertOutcome? = nil,
        historyPrune: PruneOutcome? = nil,
        alertPrune: PruneOutcome? = nil,
        publishedAt: Date? = nil
    ) {
        self.sync = sync
        self.alerts = alerts
        self.historyPrune = historyPrune
        self.alertPrune = alertPrune
        self.publishedAt = publishedAt
    }
}

public actor CycleCoordinator {
    public static let pruneInterval: TimeInterval = 86_400

    public let sync: SyncEngine
    private let alerts: AlertEngine
    private let now: @Sendable () -> Date
    private var isRunning = false
    private var preparation: Task<Bool, Never>?
    private var lastPrune: Date?

    public init(sync: SyncEngine, alerts: AlertEngine, now: @escaping @Sendable () -> Date = Date.init) {
        self.sync = sync
        self.alerts = alerts
        self.now = now
    }

    public func prepare() async {
        let task: Task<Bool, Never>
        if let preparation {
            task = preparation
        } else {
            let alerts = alerts
            task = Task { await alerts.prime() }
            preparation = task
        }
        if await !task.value, preparation == task {
            preparation = nil
        }
    }

    public func run() async -> CycleReport? {
        if isRunning { return nil }
        isRunning = true
        defer { isRunning = false }

        await prepare()
        let outcome = await sync.runCycle()
        guard outcome == .published, let snapshot = await sync.lastSnapshot else {
            return CycleReport(sync: outcome)
        }
        let alertOutcome = await alerts.evaluate(snapshot)
        var historyPrune: PruneOutcome?
        var alertPrune: PruneOutcome?
        let current = now()
        if lastPrune.map({ current.timeIntervalSince($0) >= Self.pruneInterval }) ?? true {
            lastPrune = current
            historyPrune = await sync.prune()
            alertPrune = await alerts.prune()
        }
        return CycleReport(
            sync: outcome,
            alerts: alertOutcome,
            historyPrune: historyPrune,
            alertPrune: alertPrune,
            publishedAt: snapshot.generatedAt
        )
    }
}
#endif
