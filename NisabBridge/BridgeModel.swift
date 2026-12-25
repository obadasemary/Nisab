import Foundation
import NisabCore
import Observation
import os

@Observable
@MainActor
final class BridgeModel {
    static let cycleInterval: Duration = .seconds(300)

    private(set) var status = BridgeStatus.starting
    private(set) var lastPush: Date?
    private(set) var lastError: String?
    private(set) var lastCostPush: Date?
    private(set) var lastCostError: String?
    private(set) var lastAlert: AlertEvent?
    private(set) var lastAlertError: String?
    var loginItemStatus = LoginItemStatus.unknown
    var loginItemError: String?

    private(set) var codexReading = MacSetup.CodexReading.unknown
    private(set) var hasCheckedCodex = false
    private(set) var isCheckingCodex = false
    private(set) var cliPath: String?

    @ObservationIgnored private let locator = CodexBarLocator()
    @ObservationIgnored private var scheduler: CycleScheduler?
    @ObservationIgnored private var costEngine: CostSyncEngine?
    @ObservationIgnored private var usageEngine: SyncEngine?
    @ObservationIgnored var onHealthyReading: (() -> Void)?
    @ObservationIgnored private var isSetupCycle = false
    @ObservationIgnored private var setupCheckID: UUID?
    @ObservationIgnored private var activeCycle: Task<Void, Never>?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private let pause = SyncPause()
    @ObservationIgnored private let logger = Logger(subsystem: "com.SamuraiStudios.NisabBridge", category: "sync")

    func start() {
        guard loop == nil else { return }
        let (coordinator, usageEngine, costEngine) = makeEngines()
        let scheduler = CycleScheduler(usage: coordinator, cost: costEngine)
        self.scheduler = scheduler
        self.costEngine = costEngine
        self.usageEngine = usageEngine
        loop = Task {
            await coordinator.prepare()
            await run(scheduler)
        }
    }

    func syncForSetup() async {
        guard !isCheckingCodex, let scheduler else { return }
        let id = UUID()
        setupCheckID = id
        isCheckingCodex = true
        defer {
            if setupCheckID == id {
                isCheckingCodex = false
                isSetupCycle = false
            }
        }
        while let activeCycle { await activeCycle.value }
        isSetupCycle = true
        await startCycle(scheduler)?.value
    }

    private func startCycle(_ scheduler: CycleScheduler, includingCost: Bool = false) -> Task<Void, Never>? {
        guard !pause.isOn else {
            logger.notice("Cycle skipped: updating")
            return nil
        }
        guard activeCycle == nil else {
            status = .skippedBusy
            logger.notice("Cycle skipped: busy")
            return nil
        }
        let task = Task {
            await cycle(scheduler, includingCost: includingCost)
            activeCycle = nil
        }
        activeCycle = task
        return task
    }

    private func run(_ scheduler: CycleScheduler) async {
        let clock = ContinuousClock()
        var deadline = clock.now
        while !Task.isCancelled {
            deadline = max(deadline, clock.now)
            await startCycle(scheduler)?.value
            deadline += Self.cycleInterval
            do {
                try await clock.sleep(until: deadline)
            } catch {
                return
            }
        }
    }

    private func makeEngines() -> (CycleCoordinator, SyncEngine, CostSyncEngine) {
        let locator = locator
        let cli = CLIRunner(locate: { locator.locate() })
        let config = SyncEngineConfig(
            macName: Self.macName(),
            helperVersion: BridgeVersion.current,
            cliVersion: "unknown",
            helperBuild: Self.helperBuild()
        )
        let store = CloudKitStore()
        let sync = SyncEngine(cli: cli, store: store, config: config, compatibilityStorage: makeCompatibilityStorage())
        let coordinator = CycleCoordinator(
            sync: sync,
            alerts: AlertEngine(store: CloudKitAlertStore(), observationStorage: makeObservationStorage())
        )
        return (coordinator, sync, CostSyncEngine(cli: cli, store: store))
    }

    static func compatibilityStorage(create: Bool) throws -> FileCompatibilityStorage {
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: create
        )
        return FileCompatibilityStorage(directory: support.appending(path: "NisabBridge"))
    }

    private func makeCompatibilityStorage() -> FileCompatibilityStorage? {
        do {
            return try Self.compatibilityStorage(create: true)
        } catch {
            let description = ErrorText.sanitize(String(describing: error))
            logger.error("Watcher storage unavailable: \(description, privacy: .public)")
            return nil
        }
    }

    private func makeObservationStorage() -> FileObservationStorage? {
        #if DEBUG
        let environment = "Development"
        #else
        let environment = "Production"
        #endif
        do {
            let support = try FileManager.default.url(
                for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
            )
            return FileObservationStorage(
                url: support.appending(path: "NisabBridge/alert-observations-\(environment).json")
            )
        } catch {
            logger.error("Alert observation storage unavailable: \(ErrorText.sanitize(String(describing: error)), privacy: .public)")
            return nil
        }
    }

    private func cycle(_ scheduler: CycleScheduler, includingCost: Bool) async {
        status = .syncing
        cliPath = locator.locate()?.path(percentEncoded: false)
        let tick = await scheduler.tick(includingCost: includingCost) { [weak self] in await self?.refreshCodexReading() }
        switch tick {
        case .busy:
            status = .skippedBusy
            logger.notice("Cycle skipped: busy")
        case .ran(let report, let cost):
            handle(report)
            await logWatcherErrors()
            if let cost { await handle(cost) }
        }
    }

    private func refreshCodexReading() async {
        codexReading = await usageEngine?.lastCodexReading ?? .unknown
        hasCheckedCodex = true
        if isSetupCycle {
            isCheckingCodex = false
            isSetupCycle = false
        }
        if await usageEngine?.hasHealthyReading == true { onHealthyReading?() }
    }

    private func handle(_ report: CycleReport) {
        switch report.sync {
        case .published:
            lastPush = report.publishedAt
            lastError = nil
            status = .published
            logger.notice("Cycle published")
        case .skippedBusy:
            status = .skippedBusy
            logger.notice("Cycle skipped: busy")
        case .failed(let failure):
            lastError = failure.message
            status = .failed
            let code = failure.exitCode.map(String.init) ?? "none"
            logger.error(
                "Cycle failed: \(failure.kind.rawValue, privacy: .public) exit \(code, privacy: .public) \(failure.message, privacy: .private)"
            )
        }
        log(report)
    }

    private func logWatcherErrors() async {
        guard let usageEngine else { return }
        if let message = await usageEngine.lastVersionError {
            logger.error("CLI version check failed: \(message, privacy: .public)")
        }
        if let message = await usageEngine.lastHeartbeatSaveError {
            logger.error("Heartbeat save failed: \(message, privacy: .public)")
        }
    }

    private func handle(_ outcome: CostCycleOutcome) async {
        switch outcome {
        case .published(let providers):
            lastCostPush = Date()
            let skipped = await skippedCosts()
            lastCostError = skipped.isEmpty ? nil : String(
                localized: "Skipped: \(skipped)", locale: DisplayLocale.current, comment: "Providers whose cost could not be read, each with the reason"
            )
            logger.notice("Cost cycle published \(providers.count, privacy: .public) providers")
            if !skipped.isEmpty {
                logger.notice("Cost cycle skipped providers: \(skipped, privacy: .public)")
            }
        case .skippedBusy:
            logger.notice("Cost cycle skipped: busy")
        case .failed(let failure):
            lastCostError = failure.message
            let code = failure.exitCode.map(String.init) ?? "none"
            logger.error(
                "Cost cycle failed: \(failure.kind.rawValue, privacy: .public) exit \(code, privacy: .public) \(failure.message, privacy: .private)"
            )
            let skipped = await skippedCosts()
            if !skipped.isEmpty {
                logger.error("Cost cycle skipped providers: \(skipped, privacy: .public)")
            }
        }
    }

    private func skippedCosts() async -> String {
        let skipped = await costEngine?.lastSkipped ?? []
        return skipped.map { "\($0.provider) (\($0.reason))" }.joined(separator: ", ")
    }

    private func log(_ report: CycleReport) {
        switch report.alerts {
        case .evaluated(let fired):
            lastAlertError = nil
            let rules = fired.map(\.kind.rawValue).joined(separator: ",")
            let providers = fired.map(\.provider).joined(separator: ",")
            logger.notice("Alerts fired \(fired.count, privacy: .public) \(rules, privacy: .public) \(providers, privacy: .public)")
            if let last = fired.last {
                lastAlert = last
                logger.notice("Last alert \(last.title, privacy: .private): \(last.body, privacy: .private)")
            }
        case .skippedBusy:
            logger.notice("Alert evaluation skipped: busy")
        case .failed(let message):
            lastAlertError = message
            logger.error("Alert evaluation failed: \(message, privacy: .public)")
        case nil:
            break
        }
        log(report.historyPrune, label: "history")
        log(report.alertPrune, label: "alert")
    }

    private func log(_ outcome: PruneOutcome?, label: String) {
        switch outcome {
        case .nothingToDelete:
            logger.notice("Prune found no \(label, privacy: .public) records to delete")
        case .deleted(let count):
            logger.notice("Prune deleted \(count, privacy: .public) \(label, privacy: .public) records")
        case .failed(let message):
            logger.error("Prune of \(label, privacy: .public) records failed: \(message, privacy: .public)")
        case nil:
            break
        }
    }
}

extension BridgeModel {
    func syncNow() {
        guard let scheduler else { return }
        _ = startCycle(scheduler, includingCost: true)
    }

    var isPaused: Bool { pause.isOn }

    func pauseSyncing() async -> Bool {
        await pause.begin(waitingFor: activeCycle)
    }

    func resumeSyncing() {
        pause.end()
    }

    static func macName() -> String {
        Host.current().localizedName ?? ProcessInfo.processInfo.hostName
    }

    func syncForRemote(ifStillWanted: () -> Bool) async {
        while let activeCycle { await activeCycle.value }
        guard let scheduler, ifStillWanted() else { return }
        _ = startCycle(scheduler, includingCost: true)
    }
}

private extension BridgeModel {
    static func helperBuild() -> String {
        "\(BridgeVersion.current) (\(BridgeVersion.build)) \(executableModifiedTime())"
    }

    static func executableModifiedTime() -> String {
        guard let path = Bundle.main.executablePath,
              let date = try? FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date
        else { return "unknown" }
        return String(date.timeIntervalSince1970)
    }
}
