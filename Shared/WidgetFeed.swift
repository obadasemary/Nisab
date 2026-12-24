import CloudKit
import Foundation
import NisabCore
import WidgetKit

enum WidgetData {
    static let appGroup = SavedLanguage.appGroup
    static let kind = "NisabLimits"

    static var file: SnapshotFileStore? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
            .map { SnapshotFileStore(url: $0.appending(path: "widget-snapshot.json")) }
    }
}

protocol WidgetReadingStore: Sendable {
    func load() -> UsageSnapshot?
    func save(_ snapshot: UsageSnapshot) throws
    func delete() throws
}

extension SnapshotFileStore: WidgetReadingStore {}

struct WidgetReadingEntry: TimelineEntry {
    let date: Date
    let content: WidgetContent
}

struct WidgetFeed: Sendable {
    let store: (any WidgetReadingStore)?
    var timeout: Duration = .seconds(10)
    let fetch: @Sendable () async throws -> UsageSnapshot?

    @concurrent
    func snapshot() async -> UsageSnapshot? {
        let result = await fetchBeforeDeadline()
        guard let result, !Task.isCancelled else { return store?.load() }
        switch result {
        case .success(.some(let fetched)):
            try? store?.save(fetched)
            return fetched
        case .success(.none):
            try? store?.delete()
            return nil
        case .failure(let error as CKError) where error.code == .notAuthenticated:
            try? store?.delete()
            return nil
        case .failure:
            return store?.load()
        }
    }

    func timeline(providerIdentifiers: [String], maximumProviderCount: Int, isDetailed: Bool = false, now: Date? = nil) async -> (
        entries: [WidgetReadingEntry], nextFetchDate: Date
    ) {
        let snapshot = await snapshot()
        let now = now ?? .now
        let schedule = WidgetTimeline(
            snapshot: snapshot, providerIdentifiers: providerIdentifiers, maximumProviderCount: maximumProviderCount,
            isDetailed: isDetailed, now: now
        )
        let entries = schedule.dates.map { date in
            WidgetReadingEntry(date: date, content: WidgetContent(
                snapshot: snapshot, providerIdentifiers: providerIdentifiers, maximumProviderCount: maximumProviderCount,
                isDetailed: isDetailed, now: date
            ))
        }
        return (entries, schedule.nextFetchDate)
    }

    private func fetchBeforeDeadline() async -> Result<UsageSnapshot?, any Error>? {
        let race = AsyncStream<Result<UsageSnapshot?, any Error>>.makeStream(bufferingPolicy: .bufferingOldest(1))
        let request = Task {
            do {
                race.continuation.yield(.success(try await fetch()))
            } catch {
                race.continuation.yield(.failure(error))
            }
            race.continuation.finish()
        }
        let deadline = Task {
            try await Task.sleep(for: timeout)
            race.continuation.finish()
        }
        defer {
            request.cancel()
            deadline.cancel()
        }
        var iterator = race.stream.makeAsyncIterator()
        return await iterator.next()
    }
}
