import CloudKit
import Foundation
import NisabCore
import Observation
import SwiftData

@Observable @MainActor
final class AlertsRepository {
    static let retention: TimeInterval = 90 * 86_400

    private(set) var settings: AlertSettings
    private(set) var days: [AlertDay]
    private(set) var hasUnsavedChanges: Bool
    private(set) var canEdit: Bool
    private var refreshError: String?
    private var saveError: String?

    var lastError: String? { saveError ?? refreshError }
    var hasKnownSettings: Bool { canEdit }

    @ObservationIgnored private let store: any AlertStore
    @ObservationIgnored private let container: ModelContainer
    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let saveDelay: Duration
    @ObservationIgnored private let retryDelay: Duration
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private let defaults: UserDefaults?
    @ObservationIgnored private let deletions: DeletionLog?
    @ObservationIgnored private var revision = 0
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var isPaused = false
    @ObservationIgnored private var saveDeadline: ContinuousClock.Instant?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var delayTask: Task<Void, Never>?
    @ObservationIgnored private var retryTask: Task<Void, Never>?

    init(
        store: any AlertStore,
        context: ModelContext,
        saveDelay: Duration = .seconds(1),
        retryDelay: Duration = .seconds(30),
        defaults: UserDefaults? = UserDefaults(suiteName: NisabApp.appGroup) ?? .standard,
        deletions: DeletionLog? = nil,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.store = store
        self.defaults = defaults
        self.deletions = deletions
        container = context.container
        self.context = context
        self.saveDelay = saveDelay
        self.retryDelay = retryDelay
        self.now = now
        let cached = try? CachedAlertSettings.current(in: context)
        let cachedSettings = cached?.settings
        settings = cachedSettings ?? .defaults
        hasUnsavedChanges = cachedSettings != nil && cached?.isDirty == true
        canEdit = cachedSettings != nil
        days = Self.cachedDays(in: context, after: now().addingTimeInterval(-Self.retention))
        if let cachedSettings {
            AlertSettingsMirror.write(cachedSettings, to: defaults)
        }
    }

    func refresh() async {
        guard !isPaused else { return }
        let startGeneration = generation
        let startRevision = revision
        let startedDirty = hasUnsavedChanges
        if startedDirty {
            saveNow()
            await waitForSaves()
        }
        let mayUploadCache = await deletions?.allowsUploads() ?? true
        async let alertRecords = store.fetchAlerts(firedAfter: cutoff)
        async let settingsRecord = store.fetch(recordName: CloudRecords.AlertSettings.recordName)
        var failure: (any Error)?
        var uploadCachedSettings = false
        do {
            let record = try await settingsRecord
            guard generation == startGeneration else { return }
            let hadKnownSettings = canEdit
            canEdit = true
            if !startedDirty, revision == startRevision, !hasUnsavedChanges {
                if let record {
                    try adoptIfNewer(CloudRecords.alertSettings(from: record))
                } else {
                    restoreSavedCopy(unless: hadKnownSettings)
                    uploadCachedSettings = try mayUploadCache && markCleanCacheDirty()
                }
            }
            AlertSettingsMirror.write(settings, to: defaults)
        } catch {
            failure = error
        }
        do {
            try mirror(await alertRecords, from: startGeneration)
        } catch {
            failure = failure ?? error
        }
        guard generation == startGeneration else { return }
        days = Self.cachedDays(in: context, after: cutoff)
        if let failure {
            refreshError = Self.message(for: failure) ?? refreshError
        } else {
            refreshError = nil
        }
        if uploadCachedSettings {
            saveNow()
            await waitForSaves()
        }
    }

    func update(_ change: (inout AlertSettings) -> Void) {
        guard canEdit, !isPaused else { return }
        var edited = settings
        change(&edited)
        edited = edited.clamped()
        edited.updatedAt = settings.updatedAt
        guard edited != settings else { return }
        edited.updatedAt = now()
        settings = edited
        revision += 1
        hasUnsavedChanges = true
        do {
            try storeSettings(edited, isDirty: true)
        } catch {
            saveError = Self.message(for: error) ?? saveError
        }
        cancelRetry()
        saveDeadline = ContinuousClock.now.advanced(by: saveDelay)
        startSaveLoopIfNeeded()
    }

    func flushPendingSave() async {
        if hasUnsavedChanges { saveNow() }
        await waitForSaves()
    }

    func clearHistoryCache() async {
        let startGeneration = generation
        do {
            for row in try context.fetch(FetchDescriptor<CachedAlert>()) {
                context.delete(row)
            }
            try context.save()
        } catch {
            refreshError = Self.message(for: error) ?? refreshError
            return
        }
        days = []
        do {
            try mirror(await store.fetchAlerts(firedAfter: cutoff), from: startGeneration)
            refreshError = nil
        } catch {
            refreshError = Self.message(for: error) ?? refreshError
        }
        days = Self.cachedDays(in: context, after: cutoff)
    }

    private var cutoff: Date {
        now().addingTimeInterval(-Self.retention)
    }

    private func mirror(_ records: [CKRecord], from startGeneration: Int) throws {
        guard generation == startGeneration else { return }
        let events = records.compactMap { try? CloudRecords.alertEvent(from: $0) }
        let rows = try context.fetch(FetchDescriptor<CachedAlert>())
        var byKey = Dictionary(rows.map { ($0.key, $0) }) { first, _ in first }
        for event in events {
            if let row = byKey[event.key] {
                row.update(from: event)
            } else {
                let row = CachedAlert(event)
                context.insert(row)
                byKey[event.key] = row
            }
        }
        let cutoff = cutoff
        for row in byKey.values where row.firedAt < cutoff {
            context.delete(row)
        }
        try context.save()
    }

    private func adoptIfNewer(_ cloud: AlertSettings) throws {
        if let local = settings.updatedAt {
            guard let remote = cloud.updatedAt, remote > local else { return }
        }
        settings = cloud
        try storeSettings(cloud, isDirty: false)
    }

    private func markCleanCacheDirty() throws -> Bool {
        guard let row = try CachedAlertSettings.current(in: context), !row.isDirty, row.settings != nil else { return false }
        row.isDirty = true
        try context.save()
        hasUnsavedChanges = true
        return true
    }

    private func storeSettings(_ value: AlertSettings, isDirty: Bool) throws {
        AlertSettingsMirror.write(value, to: defaults)
        if let row = try CachedAlertSettings.current(in: context) {
            row.update(from: value, isDirty: isDirty)
        } else {
            context.insert(CachedAlertSettings(value, isDirty: isDirty))
        }
        try context.save()
    }

    private func saveNow() {
        guard !isPaused else { return }
        cancelRetry()
        saveDeadline = ContinuousClock.now
        delayTask?.cancel()
        startSaveLoopIfNeeded()
    }

    private func cancelRetry() {
        retryTask?.cancel()
        retryTask = nil
    }

    private func scheduleRetry() {
        guard !isPaused else { return }
        cancelRetry()
        let delay = retryDelay
        retryTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            retryTask = nil
            if hasUnsavedChanges { saveNow() }
        }
    }

    private func waitForSaves() async {
        while let task = saveTask {
            await task.value
        }
    }

    private func startSaveLoopIfNeeded() {
        guard saveTask == nil else { return }
        saveTask = Task { [weak self] in
            while let deadline = self?.saveDeadline {
                if ContinuousClock.now < deadline {
                    let delay = Task { _ = try? await Task.sleep(until: deadline, clock: .continuous) }
                    self?.delayTask = delay
                    await delay.value
                    self?.delayTask = nil
                } else {
                    await self?.saveCurrentSettings()
                }
            }
            self?.saveTask = nil
        }
    }

    private func saveCurrentSettings() async {
        saveDeadline = nil
        guard hasUnsavedChanges else { return }
        let target = revision
        let value = settings
        do {
            try await store.save([CloudRecords.record(value)])
            saveError = nil
            guard revision == target else { return }
            hasUnsavedChanges = false
            try storeSettings(value, isDirty: false)
        } catch {
            saveError = Self.message(for: error) ?? saveError
            if saveDeadline == nil { scheduleRetry() }
        }
    }
}

extension AlertsRepository {
    func pauseUploads() {
        isPaused = true
        cancelRetry()
        saveDeadline = nil
        delayTask?.cancel()
    }

    func finishUploads() async {
        await waitForSaves()
    }

    func resumeUploads() {
        isPaused = false
        if hasUnsavedChanges { saveNow() }
    }

    func forgetSettings() throws {
        try context.delete(model: CachedAlertSettings.self)
        try context.save()
        AlertSettingsMirror.remove(from: defaults)
        generation += 1
        revision += 1
        settings = .defaults
        hasUnsavedChanges = false
        canEdit = false
        saveError = nil
    }

    func forgetHistory() throws {
        try context.delete(model: CachedAlert.self)
        try context.save()
        generation += 1
        days = []
        refreshError = nil
        canEdit = true
    }

    private func restoreSavedCopy(unless hadKnownSettings: Bool) {
        guard !hadKnownSettings, let saved = defaults.flatMap(AlertSettingsMirror.read) else { return }
        settings = saved
    }

    private static func message(for error: any Error) -> String? {
        if error is CancellationError { return nil }
        if let error = error as? CKError {
            switch error.code {
            case .operationCancelled:
                return nil
            case .notAuthenticated:
                return SnapshotRepository.notAuthenticatedMessage
            default:
                break
            }
        }
        return error.localizedDescription
    }

    private static func cachedDays(in context: ModelContext, after cutoff: Date) -> [AlertDay] {
        let rows = (try? context.fetch(FetchDescriptor<CachedAlert>())) ?? []
        let events = rows.compactMap(\.event).filter { $0.firedAt >= cutoff }
        return AlertHistory.days(events, calendar: .current)
    }
}
