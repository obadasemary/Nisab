#if os(macOS)
import CloudKit
import Foundation
import os

public enum AlertOutcome: Sendable, Equatable {
    case evaluated(fired: [AlertEvent])
    case skippedBusy
    case failed(String)
}

public actor AlertEngine {
    public static let retention: TimeInterval = 90 * 86_400
    static let logger = Logger(subsystem: "com.SamuraiStudios.NisabCore", category: "alerts")

    private let store: any AlertStore
    private let observationStorage: (any ObservationStorage)?
    private let now: @Sendable () -> Date
    private var isEvaluating = false
    private var isPrimed = false
    private var lastSettings: AlertSettings?

    public private(set) var observations: [String: SessionObservation] = [:]
    public private(set) var lastFired: AlertEvent?

    public init(
        store: any AlertStore,
        observationStorage: (any ObservationStorage)?,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.store = store
        self.observationStorage = observationStorage
        self.now = now
    }

    @discardableResult
    public func prime() async -> Bool {
        guard !isPrimed else { return true }
        do {
            if let stored = try observationStorage?.load() {
                observations = stored
                isPrimed = true
                return true
            }
        } catch {
            Self.logger.error("Alert observations unreadable, priming from the snapshot: \(Self.text(error), privacy: .public)")
        }
        let record: CKRecord?
        do {
            record = try await store.fetch(recordName: CloudRecords.Snapshot.recordName)
        } catch {
            Self.logger.error("Alert baseline not primed, retrying before the next publish: \(Self.text(error), privacy: .public)")
            return false
        }
        isPrimed = true
        guard let record else { return true }
        do {
            observations = AlertRules.observations(in: try CloudRecords.snapshot(from: record))
            persistObservations()
        } catch {
            Self.logger.error("Latest snapshot unreadable, alerts start without a baseline: \(Self.text(error), privacy: .public)")
        }
        return true
    }

    public func evaluate(_ snapshot: UsageSnapshot) async -> AlertOutcome {
        if isEvaluating { return .skippedBusy }
        isEvaluating = true
        defer { isEvaluating = false }

        let settings: AlertSettings
        do {
            settings = try await currentSettings()
        } catch {
            return .failed(Self.text(error))
        }
        let candidates = AlertRules.evaluate(snapshot, previous: observations, settings: settings)
        do {
            let fired = try await fire(candidates)
            observations.merge(AlertRules.observations(in: snapshot)) { _, new in new }
            persistObservations()
            if let last = fired.last { lastFired = last }
            return .evaluated(fired: fired)
        } catch {
            return .failed(Self.text(error))
        }
    }

    public func prune() async -> PruneOutcome {
        let cutoff = now().addingTimeInterval(-Self.retention)
        do {
            let alerts = try await store.recordNames(ofType: CloudRecords.Alert.type, firedBefore: cutoff)
            let states = try await store.recordNames(ofType: CloudRecords.AlertState.type, firedBefore: cutoff)
            let names = alerts + states
            guard !names.isEmpty else { return .nothingToDelete }
            try await store.delete(recordNames: names)
            return .deleted(names.count)
        } catch {
            return .failed(Self.text(error))
        }
    }

    private func persistObservations() {
        do {
            try observationStorage?.save(observations)
        } catch {
            Self.logger.error("Alert observations not saved: \(Self.text(error), privacy: .public)")
        }
    }

    private static func text(_ error: any Error) -> String {
        ErrorText.sanitize(String(describing: error))
    }

    private func currentSettings() async throws -> AlertSettings {
        do {
            let record = try await store.fetch(recordName: CloudRecords.AlertSettings.recordName)
            let settings = record.map(CloudRecords.alertSettings(from:)) ?? .defaults
            lastSettings = settings
            return settings
        } catch {
            guard let lastSettings else { throw error }
            return lastSettings
        }
    }

    private func fire(_ candidates: [AlertCandidate]) async throws -> [AlertEvent] {
        guard !candidates.isEmpty else { return [] }
        let existing = try await store.existingRecordNames(among: Self.lookupNames(candidates))
        let plan = Self.plan(candidates, existing: existing)
        if !plan.alerts.isEmpty { try await store.save(plan.alerts) }
        if !plan.states.isEmpty { try await store.save(plan.states) }
        return plan.fired
    }

    private struct Plan {
        var alerts: [CKRecord] = []
        var states: [CKRecord] = []
        var fired: [AlertEvent] = []
    }

    private static func lookupNames(_ candidates: [AlertCandidate]) -> [String] {
        var seen: Set<String> = []
        return candidates
            .flatMap { candidate in
                candidate.lookupKeys.map { CloudRecords.AlertState.prefix + $0 }
                    + (candidate.notifies ? candidate.lookupKeys.map { CloudRecords.Alert.prefix + $0 } : [])
            }
            .filter { seen.insert($0).inserted }
    }

    private static func plan(_ candidates: [AlertCandidate], existing: Set<String>) -> Plan {
        var plan = Plan()
        for candidate in candidates {
            let event = candidate.event
            let stateHit = candidate.lookupKeys.contains { existing.contains(CloudRecords.AlertState.prefix + $0) }
            let alertHit = candidate.notifies && candidate.lookupKeys.contains { existing.contains(CloudRecords.Alert.prefix + $0) }
            if candidate.notifies, !stateHit, !alertHit {
                plan.alerts.append(CloudRecords.record(event))
                plan.fired.append(event)
            }
            if !existing.contains(CloudRecords.AlertState.prefix + event.key) {
                plan.states.append(CloudRecords.stateRecord(key: event.key, firedAt: event.firedAt))
            }
        }
        return plan
    }
}
#endif
