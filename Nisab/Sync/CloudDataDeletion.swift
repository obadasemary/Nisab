import Foundation
import NisabCore
import Observation
import os
import UIKit

@Observable @MainActor
final class CloudDataDeletion {
    enum Failure: Equatable { case notStarted, unfinished, recordsLeft }

    enum State: Equatable {
        case idle, deleting, deleted
        case failed(Failure)
    }

    private static let logger = Logger(subsystem: "com.SamuraiStudios.Nisab", category: "deletion")

    private(set) var state: State
    private(set) var progress = 0.0
    /// Changes when a deletion ends or another account signs in. Never at the start, which would cancel uploads on their way.
    private(set) var uploadRound = 0
    @ObservationIgnored var forgetOthers: (() async -> Void)?
    @ObservationIgnored var stopFollowing: (() async -> Void)?

    @ObservationIgnored private let store: (_ owner: String) -> any CloudEraseStore
    @ObservationIgnored private let log: DeletionLog
    @ObservationIgnored private var stateAccount: String?
    @ObservationIgnored private var hiddenState: State?
    @ObservationIgnored private var confirmedAccount: String?
    @ObservationIgnored private var isConfirming = false
    @ObservationIgnored private var missedCheck = false
    @ObservationIgnored private var newestLookup = 0
    @ObservationIgnored private let uploadLimit: Duration
    @ObservationIgnored private let keepAwake: (Bool) -> Void
    @ObservationIgnored private let snapshots: SnapshotRepository
    @ObservationIgnored private let costs: CostRepository
    @ObservationIgnored private let history: HistoryRepository
    @ObservationIgnored private let alerts: AlertsRepository
    @ObservationIgnored private let remote: RemoteRepository

    init(
        store: @escaping (_ owner: String) -> any CloudEraseStore, log: DeletionLog, snapshots: SnapshotRepository,
        costs: CostRepository, history: HistoryRepository, alerts: AlertsRepository, remote: RemoteRepository,
        uploadLimit: Duration = .seconds(30), keepAwake: @escaping (Bool) -> Void = { UIApplication.shared.isIdleTimerDisabled = $0 }
    ) {
        self.store = store
        self.log = log
        self.uploadLimit = uploadLimit
        self.keepAwake = keepAwake
        self.snapshots = snapshots
        self.costs = costs
        self.history = history
        self.alerts = alerts
        self.remote = remote
        state = .idle
    }

    /// Shows an unfinished deletion only to the account that started it. Lookups can overlap, and only the newest one counts.
    func checkAccount() async {
        guard state != .deleting else {
            missedCheck = true
            return
        }
        guard hasAccountState else { return }
        let lookup = nextLookup()
        let current = try? await log.currentAccount()
        guard state != .deleting else {
            missedCheck = true
            return
        }
        guard lookup == newestLookup else { return }
        guard let account = current else {
            hide()
            return
        }
        show(for: account)
    }

    private var hasAccountState: Bool { !log.isEmpty || stateAccount != nil }

    private func nextLookup() -> Int {
        newestLookup += 1
        return newestLookup
    }

    private func show(for account: String) {
        let isSameAccount = stateAccount == account
        if isSameAccount, let hiddenState { state = hiddenState }
        hiddenState = nil
        if !isSameAccount { uploadRound += 1 }
        stateAccount = account
        if log.mark(for: account) == .started {
            if state == .failed(.recordsLeft), isSameAccount { return }
            state = .failed(.unfinished)
        } else if !isSameAccount {
            state = .idle
        }
    }

    /// The result comes back when the same account is confirmed.
    private func hide() {
        guard state != .idle, state != .failed(.notStarted) else { return }
        hiddenState = state
        state = .idle
    }

    /// Asks who is signed in before the user is asked to confirm. The answer counts only for that account,
    /// and "try again" only for the account whose deletion failed.
    func confirm() async -> Bool {
        guard state != .deleting, !isConfirming else { return false }
        isConfirming = true
        defer { isConfirming = false }
        var expected: String?
        if case .failed = state { expected = stateAccount }
        let lookup = nextLookup()
        guard let account = try? await log.currentAccount() else {
            hiddenState = nil
            state = .failed(.notStarted)
            return false
        }
        if lookup == newestLookup, hasAccountState { show(for: account) }
        guard expected == nil || expected == account else { return false }
        confirmedAccount = account
        return true
    }

    func run() async {
        guard state != .deleting, let confirmed = confirmedAccount else { return }
        confirmedAccount = nil
        newestLookup += 1
        missedCheck = false
        hiddenState = nil
        progress = 0
        state = .deleting
        keepAwake(true)
        alerts.pauseUploads()
        remote.pauseUploads()
        state = await delete(for: confirmed)
        keepAwake(false)
        alerts.resumeUploads()
        remote.resumeUploads()
        uploadRound += 1
        if missedCheck { await checkAccount() }
    }

    private func delete(for confirmed: String) async -> State {
        guard let account = try? await log.currentAccount() else { return .failed(.notStarted) }
        stateAccount = account
        guard confirmed == account else { return failure(for: account) }
        do {
            try await firstAnswer(within: uploadLimit) { [alerts, remote] in
                await alerts.finishUploads()
                await remote.finishUploads()
            }
            let eraser = eraser(for: account)
            let names = try await eraser.recordNames()
            try alerts.forgetSettings()
            log.start(account, names: names)
            try await eraser.erase(names) { [weak self] in await self?.show($0) }
            try await forgetCopies()
            log.finish(account)
            return .deleted
        } catch CloudEraseError.recordsLeft {
            return .failed(.recordsLeft)
        } catch {
            let error = error as NSError
            Self.logger.error("Deletion stopped: \(error.domain, privacy: .public) \(error.code)")
            return await failureNow(after: account)
        }
    }

    private func failure(for account: String) -> State {
        .failed(log.mark(for: account) == .started ? .unfinished : .notStarted)
    }

    private func failureNow(after account: String) async -> State {
        guard let current = try? await log.currentAccount(), current != account else { return failure(for: account) }
        stateAccount = current
        return log.mark(for: account) == .started && log.mark(for: current) != .started ? .idle : failure(for: current)
    }

    private func show(_ progress: Double) {
        self.progress = progress
    }

    private func eraser(for account: String) -> CloudEraser {
        let bound = AccountBoundEraseStore(store: store(account), owner: account) { [log] in try await log.currentAccount() }
        return CloudEraser(store: bound, knownNames: knownNames().union(log.names(for: account)), found: { [log] in
            await log.add($0, for: account)
        })
    }

    private func knownNames() -> Set<String> {
        let devices = [remote.registeredDeviceID, UIDevice.current.identifierForVendor?.uuidString].compactMap(\.self)
        let alertKeys = alerts.days.flatMap(\.events).map(\.key)
        return Set(devices.map { CloudRecords.RemoteDevice.prefix + $0 })
            .union(costs.histories.keys.map { CloudRecords.CostHistory.recordName(provider: $0) })
            .union(alertKeys.flatMap { [CloudRecords.Alert.prefix + $0, CloudRecords.AlertState.prefix + $0] })
    }

    private func forgetCopies() async throws {
        try snapshots.forget()
        try costs.forget()
        try history.forget()
        try alerts.forgetHistory()
        remote.forget()
        await stopFollowing?()
        await forgetOthers?()
        guard await !snapshots.hasWidgetCopy() else { throw CocoaError(.fileWriteUnknown) }
    }
}
