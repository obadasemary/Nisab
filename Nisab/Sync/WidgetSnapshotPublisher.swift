import Foundation
import NisabCore
import Synchronization
import UIKit
import WidgetKit

@MainActor
final class WidgetSnapshotPublisher {
    private enum Update: Sendable {
        case save(UsageSnapshot)
        case remove
    }

    private let store: SnapshotFileStore
    private let read: @Sendable () async -> UsageSnapshot?
    private let reload: () -> Void
    private var pending: Task<Void, Never>?
    private var queuedWrites = 0
    private var paused = false
    private var deferred: UsageSnapshot?

    init(
        store: SnapshotFileStore, read: (@Sendable () async -> UsageSnapshot?)? = nil,
        reload: @escaping () -> Void = { WidgetCenter.shared.reloadTimelines(ofKind: WidgetData.kind) }
    ) {
        self.store = store
        self.read = read ?? { store.load() }
        self.reload = reload
    }

    func save(_ snapshot: UsageSnapshot) {
        guard !paused else {
            deferred = snapshot
            return
        }
        enqueue(.save(snapshot))
    }

    func remove() {
        deferred = nil
        enqueue(.remove)
    }

    var hasFile: Bool { store.exists }

    @concurrent nonisolated
    func savedReading() async -> UsageSnapshot? {
        await read()
    }

    func finishPendingWork() async {
        await pending?.value
    }

    func pause() -> Task<Void, Never>? {
        paused = true
        return queuedWrites > 0 ? pending : nil
    }

    func resume() {
        paused = false
        guard let snapshot = deferred else { return }
        deferred = nil
        enqueue(.save(snapshot))
    }

    private func enqueue(_ update: Update) {
        let previous = pending
        queuedWrites += 1
        pending = Task {
            await previous?.value
            await write(update)
            queuedWrites -= 1
        }
    }

    private func write(_ update: Update) async {
        let assertion = WidgetFileAssertion()
        guard assertion.begin() else { return }
        let store = store
        let expired = assertion.expired
        let changed = await Task.detached(priority: .utility) {
            let before = Self.content(store.load())
            guard !expired.value.withLock({ $0 }) else { return false }
            do {
                switch update {
                case .save(let snapshot):
                    guard before != Self.content(snapshot) else { return false }
                    try store.save(snapshot)
                case .remove:
                    try store.delete()
                }
                return before != Self.content(store.load())
            } catch {
                return false
            }
        }.value
        assertion.end()
        if changed { reload() }
    }

    private nonisolated static func content(_ snapshot: UsageSnapshot?) -> WidgetContent? {
        guard let snapshot else { return nil }
        return WidgetContent(snapshot: snapshot, maximumProviderCount: snapshot.providers.count, isDetailed: true, now: snapshot.generatedAt)
    }
}

@MainActor
private final class WidgetFileAssertion {
    final class Expiration: Sendable {
        let value = Mutex(false)
    }

    let expired = Expiration()
    private var identifier = UIBackgroundTaskIdentifier.invalid

    func begin() -> Bool {
        identifier = UIApplication.shared.beginBackgroundTask(withName: "Widget snapshot") { [weak self] in
            guard let self else { return }
            expired.value.withLock { $0 = true }
            end()
        }
        return identifier != .invalid
    }

    func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}
