import CloudKit
import Foundation
import NisabCore
import Observation
import SwiftData

@Observable @MainActor
final class HistoryRepository {
    static let refreshInterval: TimeInterval = 900
    private static let overlap: TimeInterval = 2 * 3600
    private static let coverageTolerance: TimeInterval = 3600

    private(set) var points: [String: [HistoryPoint]]
    private(set) var lastFetchAt: Date?

    @ObservationIgnored private var worker: Task<Void, Never>?
    @ObservationIgnored private var cacheGeneration = 0
    @ObservationIgnored private var pending: Request?

    @ObservationIgnored private let store: any CloudStore
    @ObservationIgnored private let container: ModelContainer
    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let now: @Sendable () -> Date

    private struct Plan {
        let provider: String
        let start: Date
        let kept: [HistoryPoint]
        let newerThan: Date
        let incremental: Bool
    }

    private struct Request {
        let usages: [ProviderUsage]
        let force: Bool
    }

    private struct HourBucket: Hashable {
        let provider: String
        let hour: Int
    }

    init(store: any CloudStore, context: ModelContext, now: @escaping @Sendable () -> Date = Date.init) {
        self.store = store
        container = context.container
        self.context = context
        self.now = now
        let rows = (try? context.fetch(FetchDescriptor<CachedHistory>())) ?? []
        points = Dictionary(rows.compactMap { row in (try? row.points()).map { (row.provider, $0) } }) { first, _ in first }
    }

    func refresh(usages: [ProviderUsage], force: Bool = false) async {
        if worker != nil {
            pending = Request(usages: usages, force: force || pending?.force == true)
            return
        }
        if !force, !needsFetch(usages) { return }
        let task = Task { await drain(usages) }
        worker = task
        await task.value
    }

    func clearCache() {
        try? forget()
    }

    func forget() throws {
        try context.delete(model: CachedHistory.self)
        try context.save()
        cacheGeneration += 1
        points = [:]
        lastFetchAt = nil
    }

    private func drain(_ usages: [ProviderUsage]) async {
        var current = usages
        while true {
            await fetch(current, generation: cacheGeneration)
            guard let next = pending else { break }
            pending = nil
            guard next.force || needsFetch(next.usages) else { break }
            current = next.usages
        }
        worker = nil
    }

    private func fetch(_ usages: [ProviderUsage], generation: Int) async {
        let plans = usages.compactMap(plan(for:))
        guard !plans.isEmpty else { return }
        var failed = false
        for plan in plans {
            do {
                let records = try await store.fetchHistory(provider: plan.provider, newerThan: plan.newerThan)
                guard generation == cacheGeneration else { return }
                try write(plan, fetched: records)
            } catch {
                if error is CancellationError || (error as? CKError)?.code == .operationCancelled { return }
                guard generation == cacheGeneration else { return }
                failed = true
            }
        }
        if !failed { lastFetchAt = now() }
    }

    private func needsFetch(_ usages: [ProviderUsage]) -> Bool {
        guard let lastFetchAt, now().timeIntervalSince(lastFetchAt) < Self.refreshInterval else { return true }
        return usages.contains { usage in
            guard let start = QuotaPace.historyStart(for: usage) else { return false }
            guard let row = row(for: usage.provider) else { return true }
            return !covers(row, from: start)
        }
    }

    private func covers(_ row: CachedHistory, from start: Date) -> Bool {
        row.coveredFrom <= start.addingTimeInterval(Self.coverageTolerance)
    }

    private func plan(for usage: ProviderUsage) -> Plan? {
        guard let start = QuotaPace.historyStart(for: usage) else { return nil }
        let kept = (points[usage.provider] ?? []).filter { $0.capturedAt >= start }
        if let row = row(for: usage.provider), covers(row, from: start), let last = kept.last {
            return Plan(provider: usage.provider, start: start, kept: kept, newerThan: last.capturedAt.addingTimeInterval(-Self.overlap), incremental: true)
        }
        return Plan(provider: usage.provider, start: start, kept: kept, newerThan: start.addingTimeInterval(-1), incremental: false)
    }

    private func write(_ plan: Plan, fetched records: [CKRecord]) throws {
        let fetched = records
            .compactMap { try? CloudRecords.historyPoint(from: $0) }
            .filter { $0.provider == plan.provider && $0.capturedAt >= plan.start }
        var byHour: [HourBucket: HistoryPoint] = [:]
        for point in plan.kept + fetched {
            let bucket = HourBucket(provider: point.provider, hour: Int((point.capturedAt.timeIntervalSince1970 / 3600).rounded(.down)))
            if let existing = byHour[bucket], existing.capturedAt >= point.capturedAt { continue }
            byHour[bucket] = point
        }
        let merged = byHour.values.sorted { $0.capturedAt < $1.capturedAt }
        if let row = row(for: plan.provider) {
            let previous = (coveredFrom: row.coveredFrom, payload: row.payload)
            do {
                try row.update(coveredFrom: plan.incremental ? max(row.coveredFrom, plan.start) : plan.start, points: merged)
                try context.save()
            } catch {
                row.coveredFrom = previous.coveredFrom
                row.payload = previous.payload
                throw error
            }
        } else {
            let row = try CachedHistory(provider: plan.provider, coveredFrom: plan.start, points: merged)
            context.insert(row)
            do {
                try context.save()
            } catch {
                context.delete(row)
                throw error
            }
        }
        points[plan.provider] = merged
    }

    private func row(for provider: String) -> CachedHistory? {
        var descriptor = FetchDescriptor<CachedHistory>(predicate: #Predicate { $0.provider == provider })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }
}
