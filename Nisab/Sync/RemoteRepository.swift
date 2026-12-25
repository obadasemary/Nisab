import CloudKit
import Foundation
import NisabCore
import Observation
import os

@Observable @MainActor
final class RemoteRepository {
    enum Status: Equatable {
        case idle
        case asking
        case syncing(macName: String)
        case noAnswer
        case slow
        case notSent(String)
    }

    static let availabilityKey = "remoteAvailability"
    static let pollInterval: Duration = .seconds(5)

    private static let logger = Logger(subsystem: "com.SamuraiStudios.Nisab", category: "remote")
    private static let macLifetime: TimeInterval = 90 * 86_400

    private(set) var availability: RemoteAvailability {
        didSet {
            guard availability != oldValue else { return }
            defaults?.set(availability.rawValue, forKey: Self.availabilityKey)
        }
    }
    private(set) var status = Status.idle
    private var wait: RemoteSyncWait?

    @ObservationIgnored private let store: (any RemoteStore)?
    @ObservationIgnored private let snapshots: SnapshotRepository
    @ObservationIgnored private let defaults: UserDefaults?
    @ObservationIgnored private let deletions: DeletionLog?
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private let sleep: @Sendable (Duration) async throws -> Void
    @ObservationIgnored private let answerLimit: Duration
    @ObservationIgnored private var startSnapshotAt: Date?
    @ObservationIgnored private var uploads: [UUID: Task<Void, any Error>] = [:]
    @ObservationIgnored private var isPaused = false

    init(
        store: (any RemoteStore)?,
        snapshots: SnapshotRepository,
        defaults: UserDefaults?,
        deletions: DeletionLog? = nil,
        answerLimit: Duration = .seconds(30),
        now: @escaping @Sendable () -> Date = RemoteRepository.steadyClock(),
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.store = store
        self.snapshots = snapshots
        self.defaults = defaults
        self.deletions = deletions
        self.answerLimit = answerLimit
        self.now = now
        self.sleep = sleep
        availability = defaults?.string(forKey: Self.availabilityKey).flatMap(RemoteAvailability.init(rawValue:)) ?? .unknown
    }

    var isWaiting: Bool { wait != nil }
    var registeredDeviceID: String? { defaults.flatMap(DeviceRegistration.init(defaults:))?.id }

    func refresh() async {
        guard let store else { return }
        clearOldMessage()
        _ = try? await readMacs(from: store)
    }

    func syncNow() async {
        guard let store, !isPaused, status != .asking, !isWaiting else { return }
        status = .asking
        startSnapshotAt = snapshots.snapshot?.generatedAt
        do {
            guard try await firstAnswer(within: answerLimit, of: refreshSnapshots) else {
                status = snapshots.state == .error(SnapshotRepository.notAuthenticatedMessage) ? .idle : .notSent(Self.notSentMessage)
                return
            }
            startSnapshotAt = snapshots.snapshot?.generatedAt
            let heartbeatAt = snapshots.heartbeat?.lastSeenAt
            _ = try await firstAnswer(within: answerLimit) { try await self.readMacs(from: store) }
            guard availability == .on else {
                status = .idle
                return
            }
            let request = RemoteRequest(id: UUID().uuidString, sentAt: now())
            try await firstAnswer(within: answerLimit) {
                try await self.upload { try await store.save(CloudRecords.record(request)) }
            }
            wait = RemoteSyncWait(requestID: request.id, startedAt: now(), snapshotAt: startSnapshotAt, heartbeatAt: heartbeatAt)
        } catch {
            Self.log("Sync request", error)
            status = .notSent(Self.message(for: error))
        }
    }

    func follow() async {
        while isWaiting, !Task.isCancelled {
            let reading = await read()
            guard !Task.isCancelled, let step = wait?.step(reading, now: now()) else { return }
            if step.isFinal { wait = nil }
            status = Self.status(after: step)
            guard !step.isFinal else { return }
            do {
                try await sleep(Self.pollInterval)
            } catch {
                return
            }
        }
    }

    func registerDevice(_ device: RemoteDevice?) async {
        guard let store, let defaults, let device else { return }
        let registration = DeviceRegistration(device)
        guard registration.isDue(after: DeviceRegistration(defaults: defaults)), await allowsUploads(to: store) else { return }
        do {
            try await upload {
                try await store.save(CloudRecords.record(device))
                registration.save(in: defaults)
            }
        } catch {
            Self.log("Device record", error)
        }
    }

    func pauseUploads() {
        isPaused = true
    }

    func finishUploads() async {
        for upload in uploads.values {
            _ = await upload.result
        }
    }

    func resumeUploads() {
        isPaused = false
    }

    func forget() {
        defaults?.removeObject(forKey: DeviceRegistration.key)
        wait = nil
        status = .idle
        availability = .unknown
    }

    private func upload(_ save: @escaping @MainActor () async throws -> Void) async throws {
        guard !isPaused else { throw CancellationError() }
        let id = UUID()
        let task = Task { try await save() }
        uploads[id] = task
        defer { uploads[id] = nil }
        try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    private func allowsUploads(to store: any RemoteStore) async -> Bool {
        guard let deletions else { return true }
        return await deletions.allowsUploads { [snapshots] in
            guard snapshots.heartbeat != nil else { return false }
            return (try? await store.fetch(recordName: CloudRecords.Heartbeat.recordName)) != nil
        }
    }

    private func clearOldMessage() {
        switch status {
        case .idle, .asking, .syncing: return
        case .noAnswer, .slow, .notSent: break
        }
        guard let newest = snapshots.snapshot?.generatedAt, startSnapshotAt.map({ newest > $0 }) ?? true else { return }
        status = .idle
    }

    private func refreshSnapshots() async -> Bool {
        while !Task.isCancelled {
            switch await snapshots.refresh() {
            case .answered: return true
            case .failed: return false
            case .superseded: continue
            }
        }
        return false
    }

    private func read() async -> RemoteSyncWait.Reading? {
        guard let store, (try? await firstAnswer(within: answerLimit, of: refreshSnapshots)) == true else { return nil }
        let (macs, requestID) = await readRemoteRecords(from: store)
        return RemoteSyncWait.Reading(
            snapshotAt: snapshots.snapshot?.generatedAt,
            heartbeat: snapshots.heartbeat,
            macs: macs,
            requestID: requestID
        )
    }

    private func readRemoteRecords(from store: any RemoteStore) async -> (macs: [RemoteMac]?, requestID: String?) {
        async let macs = try? firstAnswer(within: answerLimit) { try await self.readMacs(from: store) }
        async let request = try? firstAnswer(within: answerLimit) {
            try await store.fetch(recordName: CloudRecords.RemoteRequest.syncRecordName)
        }
        return await (macs, request.flatMap { try? CloudRecords.remoteRequest(from: $0).id })
    }

    private func readMacs(from store: any RemoteStore) async throws -> [RemoteMac] {
        do {
            let records = try await store.records(ofType: CloudRecords.RemoteMac.type, updatedAfter: now().addingTimeInterval(-Self.macLifetime))
            let macs = records.compactMap { try? CloudRecords.remoteMac(from: $0) }
            availability = RemoteAvailability(macs: macs, heartbeat: snapshots.heartbeat)
            return macs
        } catch RemoteStoreError.typeMissing {
            availability = .unknown
            return []
        }
    }

    private static func status(after step: RemoteSyncWait.Step) -> Status {
        switch step {
        case .asking: .asking
        case .syncing(let macName): .syncing(macName: macName)
        case .noAnswer: .noAnswer
        case .slow: .slow
        case .done, .failed, .switchedOff, .unreachable: .idle
        }
    }

    private static var notSentMessage: String {
        String(localized: "Couldn’t send the request. Check your internet connection.", locale: DisplayLocale.current)
    }

    private static func message(for error: any Error) -> String {
        (error as? CKError)?.code == .notAuthenticated ? SnapshotRepository.notAuthenticatedMessage : notSentMessage
    }

    nonisolated static func steadyClock() -> @Sendable () -> Date {
        let date = Date.now
        let start = ContinuousClock.now
        return { date.addingTimeInterval((ContinuousClock.now - start) / .seconds(1)) }
    }

    private static func log(_ what: String, _ error: any Error) {
        let error = error as NSError
        logger.error("\(what, privacy: .public) not saved: \(error.domain, privacy: .public) \(error.code)")
    }
}
