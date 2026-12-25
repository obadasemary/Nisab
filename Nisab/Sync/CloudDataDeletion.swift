import Foundation
import NisabCore
import Observation
import os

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

    private static let logger = Logger(subsystem: "com.SamuraiStudios.Nisab", category: "deletion")

    private(set) var state: State

    @ObservationIgnored private let eraser: CloudEraser
    @ObservationIgnored private let snapshots: SnapshotRepository
    @ObservationIgnored private let costs: CostRepository
    @ObservationIgnored private let history: HistoryRepository
    @ObservationIgnored private let alerts: AlertsRepository
    @ObservationIgnored private let remote: RemoteRepository
    @ObservationIgnored private let defaults: UserDefaults

    init(
        store: any CloudEraseStore, snapshots: SnapshotRepository, costs: CostRepository, history: HistoryRepository,
        alerts: AlertsRepository, remote: RemoteRepository, defaults: UserDefaults
    ) {
        eraser = CloudEraser(store: store)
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
        state = .deleting
        await alerts.pauseUploads()
        await remote.pauseUploads()
        state = await delete()
        alerts.resumeUploads()
        remote.resumeUploads()
    }

    private func delete() async -> State {
        do {
            let names = try await eraser.recordNames()
            try alerts.forgetSettings()
            Mark.started.save(in: defaults)
            try await eraser.erase(names)
            try await forgetCopies()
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

    private func forgetCopies() async throws {
        try snapshots.forget()
        try costs.forget()
        try history.forget()
        try alerts.forgetHistory()
        remote.forget()
        await snapshots.widgetPublisher?.finishPendingWork()
    }
}
