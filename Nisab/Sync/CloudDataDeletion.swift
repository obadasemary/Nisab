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

    /// Stays until a Mac publishes again, so that this device does not put its own record back.
    enum Mark: String {
        case started, finished

        private static let key = "cloudDataDeletion"

        init?(defaults: UserDefaults) {
            guard let mark = defaults.string(forKey: Self.key).flatMap(Self.init(rawValue:)) else { return nil }
            self = mark
        }

        func save(in defaults: UserDefaults) {
            defaults.set(rawValue, forKey: Self.key)
        }

        static func remove(from defaults: UserDefaults) {
            defaults.removeObject(forKey: key)
        }
    }

    static let foundNamesKey = "cloudDataDeletionNames"
    private static let logger = Logger(subsystem: "com.SamuraiStudios.Nisab", category: "deletion")

    private(set) var state: State
    private(set) var progress = 0.0
    /// Changes only once uploads are allowed again, so that nothing on its way is cancelled at the start.
    private(set) var endedRuns = 0
    @ObservationIgnored var forgetOthers: (() async -> Void)?

    @ObservationIgnored private let store: any CloudEraseStore
    @ObservationIgnored private let uploadLimit: Duration
    @ObservationIgnored private let keepAwake: (Bool) -> Void
    @ObservationIgnored private let snapshots: SnapshotRepository
    @ObservationIgnored private let costs: CostRepository
    @ObservationIgnored private let history: HistoryRepository
    @ObservationIgnored private let alerts: AlertsRepository
    @ObservationIgnored private let remote: RemoteRepository
    @ObservationIgnored private let defaults: UserDefaults

    init(
        store: any CloudEraseStore, snapshots: SnapshotRepository, costs: CostRepository, history: HistoryRepository,
        alerts: AlertsRepository, remote: RemoteRepository, defaults: UserDefaults, uploadLimit: Duration = .seconds(30),
        keepAwake: @escaping (Bool) -> Void = { UIApplication.shared.isIdleTimerDisabled = $0 }
    ) {
        self.store = store
        self.uploadLimit = uploadLimit
        self.keepAwake = keepAwake
        self.snapshots = snapshots
        self.costs = costs
        self.history = history
        self.alerts = alerts
        self.remote = remote
        self.defaults = defaults
        state = Mark(defaults: defaults) == .started ? .failed(.unfinished) : .idle
    }

    func run() async {
        guard state != .deleting else { return }
        progress = 0
        state = .deleting
        keepAwake(true)
        alerts.pauseUploads()
        remote.pauseUploads()
        state = await delete()
        keepAwake(false)
        alerts.resumeUploads()
        remote.resumeUploads()
        endedRuns += 1
    }

    private func delete() async -> State {
        do {
            try await firstAnswer(within: uploadLimit) { [alerts, remote] in
                await alerts.finishUploads()
                await remote.finishUploads()
            }
            let eraser = CloudEraser(store: store, knownNames: knownNames(), found: { [weak self] in await self?.remember($0) })
            let names = try await eraser.recordNames()
            try alerts.forgetSettings()
            remember(names)
            Mark.started.save(in: defaults)
            try await eraser.erase(names) { [weak self] in await self?.show($0) }
            try await forgetCopies()
            defaults.removeObject(forKey: Self.foundNamesKey)
            Mark.finished.save(in: defaults)
            return .deleted
        } catch CloudEraseError.recordsLeft {
            return .failed(.recordsLeft)
        } catch {
            let error = error as NSError
            Self.logger.error("Deletion stopped: \(error.domain, privacy: .public) \(error.code)")
            return .failed(Mark(defaults: defaults) == .started ? .unfinished : .notStarted)
        }
    }

    private func show(_ progress: Double) {
        self.progress = progress
    }

    private func remember(_ names: [String]) {
        defaults.set(rememberedNames.union(names).sorted(), forKey: Self.foundNamesKey)
    }

    private var rememberedNames: Set<String> {
        Set(defaults.stringArray(forKey: Self.foundNamesKey) ?? [])
    }

    private func knownNames() -> Set<String> {
        let devices = [DeviceRegistration(defaults: defaults)?.id, UIDevice.current.identifierForVendor?.uuidString].compactMap(\.self)
        let alertKeys = alerts.days.flatMap(\.events).map(\.key)
        return rememberedNames
            .union(devices.map { CloudRecords.RemoteDevice.prefix + $0 })
            .union(costs.histories.keys.map { CloudRecords.CostHistory.recordName(provider: $0) })
            .union(alertKeys.flatMap { [CloudRecords.Alert.prefix + $0, CloudRecords.AlertState.prefix + $0] })
    }

    private func forgetCopies() async throws {
        try snapshots.forget()
        try costs.forget()
        try history.forget()
        try alerts.forgetHistory()
        remote.forget()
        await forgetOthers?()
        guard await snapshots.loadWidgetReading() == nil else { throw CocoaError(.fileWriteUnknown) }
    }
}
