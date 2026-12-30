import CloudKit
import Foundation
import NisabCore
import Observation
import SwiftData

@Observable @MainActor
final class SnapshotRepository {
    enum State: Equatable {
        case empty
        case loaded
        case error(String)
    }

    enum RefreshResult {
        case answered
        case superseded
        case failed
    }

    enum FetchOutcome { case readings, noRecord, signedOut }

    static let notAuthenticatedMessage = String(localized: "Sign in to iCloud in Settings to sync from your Mac", locale: DisplayLocale.current)

    private(set) var snapshot: UsageSnapshot?
    private(set) var heartbeat: Heartbeat?
    private(set) var state: State
    private(set) var lastFetchAt: Date?
    private(set) var lastHealthyReadings: [String: ProviderReading] = [:]
    @ObservationIgnored private(set) var lastOutcome: FetchOutcome?

    @ObservationIgnored private let store: any CloudStore
    @ObservationIgnored private let container: ModelContainer
    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored var onFetched: (@MainActor (FetchOutcome, UsageSnapshot?) async -> Void)?
    @ObservationIgnored let widgetPublisher: WidgetSnapshotPublisher?
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private let isSignedOut: () async -> Bool
    @ObservationIgnored private var lastRequest = 0
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var oldestAcceptedRequest = 0
    @ObservationIgnored private var lastAnsweredRequest = 0

    init(
        store: any CloudStore,
        context: ModelContext,
        now: @escaping @Sendable () -> Date = Date.init,
        widgetPublisher: WidgetSnapshotPublisher? = nil,
        isSignedOut: @escaping () async -> Bool = { true }
    ) {
        self.isSignedOut = isSignedOut
        self.widgetPublisher = widgetPublisher
        self.store = store
        container = context.container
        self.context = context
        self.now = now
        let cachedSnapshot = (try? context.fetch(FetchDescriptor<CachedSnapshot>()))?.first.flatMap { try? $0.usageSnapshot() }
        snapshot = cachedSnapshot
        heartbeat = (try? context.fetch(FetchDescriptor<CachedHeartbeat>()))?.first?.heartbeat
        state = cachedSnapshot == nil ? .empty : .loaded
        for row in (try? context.fetch(FetchDescriptor<CachedProviderReading>())) ?? [] {
            lastHealthyReadings[row.provider] = try? row.reading()
        }
        if let cachedSnapshot { try? saveReadings(from: cachedSnapshot) }
    }

    var isStale: Bool {
        guard let snapshot else { return false }
        return Freshness.isStale(generatedAt: snapshot.generatedAt, now: now())
    }

    var staleMessage: String? {
        guard let snapshot else { return nil }
        let currentDate = now()
        guard Freshness.isStale(generatedAt: snapshot.generatedAt, now: currentDate) else { return nil }
        let timestamp = ReadingTimestamp(snapshot.generatedAt, now: currentDate)
        if let day = timestamp.day {
            return String(localized: "Last data from the Mac on \(day) at \(timestamp.time)", locale: DisplayLocale.current, comment: "A date, then a time")
        }
        return String(localized: "Last data from the Mac at \(timestamp.time)", locale: DisplayLocale.current, comment: "A time today")
    }

    func loadWidgetReading() async -> UsageSnapshot? {
        let startGeneration = generation
        await widgetPublisher?.finishPendingWork()
        let reading = await widgetPublisher?.savedReading()
        return generation == startGeneration ? reading : nil
    }

    func hasWidgetCopy() async -> Bool {
        await widgetPublisher?.finishPendingWork()
        return widgetPublisher?.hasFile ?? false
    }

    func useWidgetReading(_ reading: UsageSnapshot) {
        guard snapshot.map({ $0.generatedAt < reading.generatedAt }) ?? true else { return }
        try? saveReadings(from: reading)
        snapshot = reading
        state = .loaded
    }

    @discardableResult
    func refresh() async -> RefreshResult {
        lastRequest += 1
        let request = lastRequest
        var reporting: Task<Void, Never>?
        do {
            async let snapshotFetch = store.fetch(recordName: CloudRecords.Snapshot.recordName)
            async let heartbeatFetch = store.fetch(recordName: CloudRecords.Heartbeat.recordName)
            let snapshotRecord = try await snapshotFetch
            guard accept(request) else { return resultOfNewerRefresh(than: request) }
            if snapshotRecord == nil { widgetPublisher?.remove() }
            let fetched = snapshotRecord.map { record in Result { try CloudRecords.snapshot(from: record) } }
            reporting = report(fetched)
            let heartbeatRecord = try await heartbeatFetch
            guard accept(request) else {
                await reporting?.value
                return resultOfNewerRefresh(than: request)
            }
            lastFetchAt = now()
            lastOutcome = try apply(snapshotResult: fetched, heartbeatRecord: heartbeatRecord)
            lastAnsweredRequest = request
            await reporting?.value
            return .answered
        } catch {
            guard request >= oldestAcceptedRequest else { return resultOfNewerRefresh(than: request) }
            handleFailure(error, request: request)
            if (error as? CKError)?.code == .notAuthenticated, await isSignedOut(), request >= oldestAcceptedRequest {
                lastOutcome = .signedOut
                await onFetched?(.signedOut, nil)
            }
            await reporting?.value
            return .failed
        }
    }

    private func report(_ fetched: Result<UsageSnapshot, any Error>?) -> Task<Void, Never>? {
        guard let onFetched, let outcome = Self.outcome(of: fetched) else { return nil }
        let snapshot = try? fetched?.get()
        return Task { await onFetched(outcome, snapshot) }
    }

    private static func outcome(of fetched: Result<UsageSnapshot, any Error>?) -> FetchOutcome? {
        switch fetched {
        case .success: .readings
        case .failure: nil
        case nil: .noRecord
        }
    }

    private func resultOfNewerRefresh(than request: Int) -> RefreshResult {
        lastAnsweredRequest > request ? .answered : .superseded
    }

    private func accept(_ request: Int) -> Bool {
        guard request >= oldestAcceptedRequest else { return false }
        oldestAcceptedRequest = request
        return true
    }

    private func apply(snapshotResult: Result<UsageSnapshot, any Error>?, heartbeatRecord: CKRecord?) throws -> FetchOutcome? {
        let heartbeatResult = heartbeatRecord.map { record in Result { try CloudRecords.heartbeat(from: record) } }
        let fetchedSnapshot = try? snapshotResult?.get()
        let fetchedHeartbeat = try? heartbeatResult?.get()
        var readings: [String: ProviderReading] = [:]
        if let fetchedSnapshot {
            readings = try upsertReadings(from: fetchedSnapshot)
            try upsert(fetchedSnapshot)
        }
        if let fetchedHeartbeat {
            try upsert(fetchedHeartbeat)
        }
        try context.save()
        lastHealthyReadings.merge(readings) { _, newer in newer }
        if let fetchedSnapshot { snapshot = fetchedSnapshot }
        if let fetchedHeartbeat { heartbeat = fetchedHeartbeat }
        if let fetchedSnapshot { widgetPublisher?.save(fetchedSnapshot) }
        let outcome = Self.outcome(of: snapshotResult)
        if case .failure(let error) = heartbeatResult {
            state = .error(error.localizedDescription)
            return outcome
        }
        if case .failure(let mappingError) = snapshotResult {
            state = .error(mappingError.localizedDescription)
        } else {
            state = snapshot == nil ? .empty : .loaded
        }
        return outcome
    }

    private func handleFailure(_ error: any Error, request: Int) {
        if error is CancellationError || (error as? CKError)?.code == .operationCancelled { return }
        if let error = error as? CKError, error.code == .notAuthenticated {
            oldestAcceptedRequest = request
            widgetPublisher?.remove()
            state = .error(Self.notAuthenticatedMessage)
        } else {
            state = .error(error.localizedDescription)
        }
    }

    func clearCache() async {
        do {
            try forget()
        } catch {
            state = .error(error.localizedDescription)
            return
        }
        await refresh()
    }

    func forget() throws {
        try context.delete(model: CachedSnapshot.self)
        try context.delete(model: CachedHeartbeat.self)
        try context.delete(model: CachedProviderReading.self)
        try context.save()
        oldestAcceptedRequest = lastRequest + 1
        generation += 1
        snapshot = nil
        heartbeat = nil
        lastHealthyReadings = [:]
        state = .empty
        widgetPublisher?.remove()
    }

    private func upsert(_ fetched: UsageSnapshot) throws {
        if let row = try context.fetch(FetchDescriptor<CachedSnapshot>()).first {
            row.update(from: fetched)
        } else {
            context.insert(CachedSnapshot(fetched))
        }
    }

    private func upsert(_ fetched: Heartbeat) throws {
        if let row = try context.fetch(FetchDescriptor<CachedHeartbeat>()).first {
            row.update(from: fetched)
        } else {
            context.insert(CachedHeartbeat(fetched))
        }
    }

    private func saveReadings(from snapshot: UsageSnapshot) throws {
        let readings = try upsertReadings(from: snapshot)
        guard !readings.isEmpty else { return }
        try context.save()
        lastHealthyReadings.merge(readings) { _, newer in newer }
    }

    private func upsertReadings(from snapshot: UsageSnapshot) throws -> [String: ProviderReading] {
        let stored = try context.fetch(FetchDescriptor<CachedProviderReading>())
        let rows = Dictionary(uniqueKeysWithValues: stored.map { ($0.provider, $0) })
        let currentDate = now()
        var readings: [String: ProviderReading] = [:]
        for usage in snapshot.providers where usage.error == nil && readings[usage.provider] == nil {
            guard ReadingOrder.accepts(snapshot.generatedAt, over: rows[usage.provider]?.observedAt, now: currentDate) else { continue }
            readings[usage.provider] = ProviderReading(usage: usage, observedAt: snapshot.generatedAt)
        }
        for row in try readings.values.map(CachedProviderReading.init) {
            if let existing = rows[row.provider] {
                existing.usageJSON = row.usageJSON
                existing.observedAt = row.observedAt
            } else {
                context.insert(row)
            }
        }
        return readings
    }
}

struct ReadingTimestamp {
    let time: String
    let day: String?

    init(_ date: Date, now: Date, locale: Locale = DisplayLocale.current) {
        time = date.formatted(.display(locale: locale).hour().minute())
        let calendar = locale.displayCalendar()
        guard !calendar.isDate(date, inSameDayAs: now) else {
            day = nil
            return
        }
        var dateStyle = Date.FormatStyle.display(locale: locale).month(.abbreviated).day()
        if calendar.component(.year, from: date) != calendar.component(.year, from: now) {
            dateStyle = dateStyle.year()
        }
        day = date.formatted(dateStyle)
    }
}
