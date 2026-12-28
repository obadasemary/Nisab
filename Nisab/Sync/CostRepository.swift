import CloudKit
import Foundation
import NisabCore
import Observation
import SwiftData

@Observable @MainActor
final class CostRepository {
    static let refreshInterval: TimeInterval = 300

    private(set) var histories: [String: CostHistory]
    private(set) var lastFetchAt: Date?
    private(set) var errorMessage: String?
    private(set) var isRefreshing = false

    @ObservationIgnored private var cacheGeneration = 0
    @ObservationIgnored private var queuedProviders: [String]?

    @ObservationIgnored private let store: any CloudStore
    @ObservationIgnored private let container: ModelContainer
    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let now: @Sendable () -> Date

    init(store: any CloudStore, context: ModelContext, now: @escaping @Sendable () -> Date = Date.init) {
        self.store = store
        container = context.container
        self.context = context
        self.now = now
        let rows = (try? context.fetch(FetchDescriptor<CachedCostHistory>())) ?? []
        histories = Dictionary(rows.compactMap { row in (try? row.costHistory()).map { (row.provider, $0) } }) { first, _ in first }
    }

    func refresh(providers: [String], force: Bool = false) async {
        if isRefreshing {
            if force { queuedProviders = providers }
            return
        }
        if !force, let lastFetchAt, now().timeIntervalSince(lastFetchAt) < Self.refreshInterval { return }
        isRefreshing = true
        defer { isRefreshing = false }
        var current = providers
        while true {
            queuedProviders = nil
            let generation = cacheGeneration
            await fetch(current, generation: generation)
            guard generation != cacheGeneration, let queued = queuedProviders else { break }
            current = queued
        }
        queuedProviders = nil
    }

    private func fetch(_ providers: [String], generation: Int) async {
        guard !providers.isEmpty else { return }

        var mappingError: (any Error)?
        var reachedCloud = false
        do {
            for provider in providers {
                let record = try await store.fetch(recordName: CloudRecords.CostHistory.recordName(provider: provider))
                guard generation == cacheGeneration else { return }
                reachedCloud = true
                guard let record else { continue }
                switch Result(catching: { try CloudRecords.costHistory(from: record) }) {
                case .success(let fetched):
                    try merge(fetched)
                case .failure(let error):
                    mappingError = error
                }
            }
            lastFetchAt = now()
            try context.save()
            errorMessage = mappingError?.localizedDescription
        } catch {
            handleFailure(error, reachedCloud: reachedCloud, generation: generation)
        }
    }

    private func handleFailure(_ error: any Error, reachedCloud: Bool, generation: Int) {
        if error is CancellationError { return }
        let ckError = error as? CKError
        if ckError?.code == .operationCancelled { return }
        guard generation == cacheGeneration else { return }
        if reachedCloud {
            lastFetchAt = now()
            try? context.save()
        }
        errorMessage = ckError?.code == .notAuthenticated ? SnapshotRepository.notAuthenticatedMessage : error.localizedDescription
    }

    func histories(order: [String]) -> [CostHistory] {
        if order.isEmpty { return histories.values.sorted { $0.provider < $1.provider } }
        var seen: Set<String> = []
        return order.filter { seen.insert($0).inserted }.compactMap { histories[$0] }
    }

    func summary(for provider: String, now: Date) -> ProviderCostSummary? {
        histories[provider].map { ProviderCostSummary($0, now: now) }
    }

    func overview(order: [String], now: Date) -> CostOverview {
        CostOverview(histories: histories(order: order), now: now)
    }

    func staleMessage(order: [String], now: Date) -> String? {
        CostFreshness.staleMessage(capturedAt: histories(order: order).map(\.capturedAt), now: now)
    }

    func namedStaleMessage(order: [String], now: Date) -> String? {
        let histories = histories(order: order)
        let names = histories
            .filter { CostFreshness.isStale(capturedAt: $0.capturedAt, now: now) }
            .map { ProviderCardModel.title(for: $0.provider) }
        return CostFreshness.staleMessage(capturedAt: histories.map(\.capturedAt), providers: names, now: now)
    }

    func clearCache() {
        do {
            try forget()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func forget() throws {
        try context.delete(model: CachedCostHistory.self)
        try context.save()
        cacheGeneration += 1
        histories = [:]
        lastFetchAt = nil
        errorMessage = nil
    }

    private func merge(_ fetched: CostHistory) throws {
        guard ReadingOrder.accepts(fetched.capturedAt, over: histories[fetched.provider]?.capturedAt, now: now()) else { return }
        let rows = try context.fetch(FetchDescriptor<CachedCostHistory>())
        if let row = rows.first(where: { $0.provider == fetched.provider }) {
            try row.update(from: fetched)
        } else {
            context.insert(try CachedCostHistory(fetched))
        }
        histories[fetched.provider] = fetched
    }
}
