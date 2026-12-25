import Foundation
import NisabCore
import Observation
import os

@Observable
@MainActor
final class RemoteAccessModel {
    enum Devices: Equatable {
        case loading, loaded([RemoteDevice]), failed
    }

    static let allowedKey = "allowRemoteAccess"
    private static let macIDKey = "remoteMacID"

    private(set) var isAllowed: Bool
    private(set) var devices = Devices.loading
    private(set) var removalFailed = false
    private(set) var removingIDs: Set<String> = []

    @ObservationIgnored private let bridge: BridgeModel
    @ObservationIgnored private let store: any RemoteStore
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var checker: RemoteChecker?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var queue = RemoteSyncQueue()
    @ObservationIgnored private var waitingSync: Task<Void, Never>?
    @ObservationIgnored private var isLoading = false
    @ObservationIgnored private var removedWhileLoading: Set<String> = []
    @ObservationIgnored private let logger = Logger(subsystem: "com.SamuraiStudios.NisabBridge", category: "remote")

    init(bridge: BridgeModel, store: any RemoteStore = CloudKitRemoteStore(), defaults: UserDefaults = .standard) {
        self.bridge = bridge
        self.store = store
        self.defaults = defaults
        isAllowed = defaults.object(forKey: Self.allowedKey) as? Bool ?? true
    }

    func start() {
        guard checker == nil else { return }
        let checker = RemoteChecker(
            inbox: RemoteInbox(store: store, handled: DefaultsHandledRequestStorage()),
            publisher: RemoteMacPublisher(store: store, id: macID(), name: BridgeModel.macName(), helperVersion: BridgeVersion.current)
        )
        self.checker = checker
        restartLoop(checker)
    }

    func setAllowed(_ allowed: Bool) {
        guard allowed != isAllowed else { return }
        isAllowed = allowed
        defaults.set(allowed, forKey: Self.allowedKey)
        if !allowed {
            waitingSync?.cancel()
            queue.drop()
        }
        if let checker { restartLoop(checker, forgettingRequest: !allowed) }
    }

    func settingsOpened() {
        removalFailed = false
        Task { await loadDevices() }
    }

    func loadDevices() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        if devices == .failed { devices = .loading }
        removedWhileLoading = []
        do {
            let cutoff = Date.now.addingTimeInterval(-RemoteMacPublisher.retention)
            let records = try await store.records(ofType: CloudRecords.RemoteDevice.type, updatedAfter: cutoff)
            devices = .loaded(RemoteDevice.newestFirst(records).filter { !removedWhileLoading.contains($0.id) })
        } catch {
            devices = .failed
            logger.error("Could not load the devices: \(Self.text(error), privacy: .public)")
        }
    }

    func remove(_ device: RemoteDevice) async {
        guard removingIDs.insert(device.id).inserted else { return }
        defer { removingIDs.remove(device.id) }
        removalFailed = false
        do {
            try await store.delete(recordNames: [CloudRecords.RemoteDevice.prefix + device.id])
            removedWhileLoading.insert(device.id)
            if case .loaded(let current) = devices { devices = .loaded(current.filter { $0.id != device.id }) }
        } catch {
            removalFailed = true
            logger.error("Could not remove a device: \(Self.text(error), privacy: .public)")
        }
    }

    private func macID() -> String {
        if let id = defaults.string(forKey: Self.macIDKey) { return id }
        let id = UUID().uuidString
        defaults.set(id, forKey: Self.macIDKey)
        return id
    }

    private func restartLoop(_ checker: RemoteChecker, forgettingRequest: Bool = false) {
        let previous = loop
        previous?.cancel()
        loop = Task {
            await previous?.value
            if forgettingRequest { await checker.forgetRequest() }
            await run(checker)
        }
    }

    private func run(_ checker: RemoteChecker) async {
        var lastReport: RemoteChecker.Report?
        while !Task.isCancelled {
            guard !bridge.isPaused else {
                try? await Task.sleep(for: .seconds(5))
                continue
            }
            let report = await checker.check(allowsSync: isAllowed) { [weak self] in await self?.requestTaken() }
            guard let report else { return }
            log(report, after: lastReport)
            lastReport = report
            do {
                try await Task.sleep(for: .seconds(report.nextCheck), tolerance: .seconds(5))
            } catch {
                return
            }
        }
    }

    private func requestTaken() {
        guard isAllowed else { return }
        logger.notice("Request taken")
        guard queue.add(at: .now) else { return }
        waitingSync = Task {
            do {
                try await Task.sleep(for: .seconds(queue.startDelay(at: .now)))
            } catch {
                return
            }
            await bridge.syncForRemote { startsWaitingSync() }
        }
    }

    private func startsWaitingSync() -> Bool {
        guard !Task.isCancelled else { return false }
        let starts = queue.start(at: .now)
        logger.notice("\(starts ? "Requested sync started" : "Requested sync dropped", privacy: .public)")
        return starts
    }

    private func log(_ report: RemoteChecker.Report, after last: RemoteChecker.Report?) {
        if let error = report.checkError {
            if last?.checkError == nil { logger.error("Check failed: \(error, privacy: .public)") }
        } else if last?.checkError != nil {
            logger.notice("Checks work again")
        }
        switch report.publish {
        case .saved: logger.notice("Remote access saved")
        case .failed(let message): logger.error("Could not save remote access: \(message, privacy: .public)")
        case .notNeeded: break
        }
        switch report.prune {
        case .deleted(let count): logger.notice("Prune deleted \(count, privacy: .public) remote records")
        case .failed(let message): logger.error("Prune of remote records failed: \(message, privacy: .public)")
        case .nothingToDelete, nil: break
        }
    }

    private static func text(_ error: any Error) -> String {
        ErrorText.sanitize(String(describing: error))
    }
}
