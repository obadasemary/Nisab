import CloudKit
import Foundation
import NisabCore
import Testing
@testable import Nisab

private let t0 = Date(timeIntervalSince1970: 1_798_000_000)

@MainActor @Suite(.endsAHang)
struct CloudDataDeletionTests {
    @Test func clearsICloudAndEveryCopyOnThisDevice() async throws {
        let rig = try DeletionRig()
        #expect(try rig.cachedRows() == 7)

        await rig.app.deletion.confirmAndRun()

        #expect(rig.app.deletion.state == .deleted)
        #expect(rig.erase.names.isEmpty)
        #expect(try rig.cachedRows() == 0)
        #expect(rig.app.snapshots.snapshot == nil)
        #expect(rig.app.snapshots.heartbeat == nil)
        #expect(rig.app.snapshots.lastHealthyReadings.isEmpty)
        #expect(rig.app.costs.histories.isEmpty)
        #expect(rig.app.history.points.isEmpty)
        #expect(rig.app.alerts.days.isEmpty)
        #expect(rig.app.alerts.settings == .defaults)
        #expect(rig.app.remote.availability == .unknown)
        #expect(rig.widgetFile.load() == nil)
        #expect(rig.defaults.data(forKey: AlertSettingsMirror.key) == nil)
        #expect(rig.defaults.dictionary(forKey: DeviceRegistration.key) == nil)
    }

    @Test func nothingUploadsAgainUntilAMacPublishes() async throws {
        let rig = try DeletionRig()
        await rig.app.deletion.confirmAndRun()

        await rig.open(rig.app, at: 7_200)
        await rig.receivePush(rig.app)
        let reopened = rig.makeApp()
        #expect(reopened.deletion.state == .idle)
        await rig.open(reopened, at: 90_000)
        await rig.receivePush(reopened)
        await rig.open(reopened, at: 180_000)

        #expect(rig.alertStore.saveAttempts == 0)
        #expect(await rig.remoteStore.saved.isEmpty)
        #expect(try rig.cachedRows() == 0)
    }

    @Test func setsUpAgainLikeANewInstall() async throws {
        let rig = try DeletionRig()
        await rig.app.deletion.confirmAndRun()
        let app = rig.makeApp()
        await rig.open(app, at: 60)

        rig.cloud.seed(CloudRecords.record(try DeletionRig.snapshot(at: t0 + 100)))
        rig.cloud.seed(CloudRecords.record(DeletionRig.heartbeat(at: t0 + 100)))
        await rig.remoteStore.seed(CloudRecords.record(DeletionRig.heartbeat(at: t0 + 100)))
        await rig.open(app, at: 120)
        await rig.open(app, at: 180)

        #expect(app.snapshots.snapshot?.generatedAt == t0 + 100)
        #expect(await rig.remoteStore.saved.map(\.recordType) == [CloudRecords.RemoteDevice.type])
        #expect(rig.alertStore.saveAttempts == 0)

        app.alerts.update { $0.weeklyDeficitPoints = 9 }
        await app.alerts.flushPendingSave()
        #expect(rig.alertStore.savedSettings.map(\.weeklyDeficitPoints) == [9])

        await rig.open(rig.makeApp(), at: 7_200)
        #expect(await rig.remoteStore.saved.count == 2)
    }

    @Test func waitsForSettingsAlreadyOnTheirWay() async throws {
        let rig = try DeletionRig()
        rig.alertStore.suspendSaves()
        rig.app.alerts.update { $0.weeklyDeficitPoints = 9 }
        await rig.alertStore.waitUntilSaveSuspended()

        let run = Task { await rig.app.deletion.confirmAndRun() }
        while rig.app.deletion.state != .deleting { await Task.yield() }
        for _ in 0..<50 { await Task.yield() }
        #expect(rig.erase.listCount == 0)

        rig.alertStore.resumeSaves()
        await run.value
        #expect(rig.app.deletion.state == .deleted)
        #expect(rig.alertStore.saveAttempts == 1)
        #expect(try rig.cachedRows() == 0)
    }

    @Test func waitsForADeviceRecordAlreadyOnItsWay() async throws {
        let rig = try DeletionRig()
        await rig.remoteStore.holdSaves()
        let registering = Task { await rig.app.remote.registerDevice(DeletionRig.device(at: 7_200)) }
        while await !rig.remoteStore.isHolding { await Task.yield() }

        let run = Task { await rig.app.deletion.confirmAndRun() }
        while rig.app.deletion.state != .deleting { await Task.yield() }
        for _ in 0..<50 { await Task.yield() }
        #expect(rig.erase.listCount == 0)

        await rig.remoteStore.releaseSaves()
        await run.value
        await registering.value
        #expect(rig.app.deletion.state == .deleted)
        #expect(rig.defaults.dictionary(forKey: DeviceRegistration.key) == nil)
    }

    @Test func anUploadThatNeverEndsDeletesNothing() async throws {
        let rig = try DeletionRig(uploadLimit: .milliseconds(50))
        rig.alertStore.suspendSaves()
        rig.app.alerts.update { $0.weeklyDeficitPoints = 9 }
        await rig.alertStore.waitUntilSaveSuspended()
        await rig.app.deletion.confirmAndRun()
        #expect(rig.app.deletion.state == .failed(.notStarted))
        #expect(rig.erase.listCount == 0)
        #expect(try rig.cachedRows() == 7)
        rig.alertStore.resumeSaves()
        await rig.app.alerts.flushPendingSave()
    }

    @Test func recordsThisDeviceKnowsAreCheckedByID() async throws {
        let device = CloudRecords.RemoteDevice.prefix + "A"
        let cost = CloudRecords.CostHistory.recordName(provider: "codex")
        let alert = CloudRecords.Alert.prefix + DeletionRig.alert.key
        let rig = try DeletionRig(names: [device, cost, alert])
        rig.erase.hideFromLists()
        await rig.app.deletion.confirmAndRun()
        #expect(rig.app.deletion.state == .deleted)
        #expect(Set(rig.erase.deleted) == [device, cost, alert])
        #expect(rig.erase.names.isEmpty)
    }

    @Test func otherLocalCopiesGoBeforeItReportsSuccess() async throws {
        let rig = try DeletionRig()
        var stateThen: CloudDataDeletion.State?
        var markThen: DeletionLog.Mark?
        rig.app.deletion.forgetOthers = {
            stateThen = rig.app.deletion.state
            markThen = rig.app.log.mark(for: "A")
        }
        await rig.app.deletion.confirmAndRun()
        #expect(stateThen == .deleting)
        #expect(markThen == .started)
    }

    @Test func keepsTheScreenOnOnlyWhileDeleting() async throws {
        let rig = try DeletionRig()
        rig.erase.holdDeletes()
        let run = Task { await rig.app.deletion.confirmAndRun() }
        while !rig.erase.isHolding { await Task.yield() }
        #expect(rig.awake.value)
        #expect(rig.app.deletion.uploadRound == 0)
        rig.erase.releaseDeletes()
        await run.value
        #expect(!rig.awake.value)
        #expect(rig.app.deletion.uploadRound == 1)
        #expect(rig.app.deletion.progress == 1)
    }

    @Test func anUnfinishedDeletionNeverUploadsTheSettingsAgain() async throws {
        let rig = try DeletionRig()
        rig.erase.failDeletes(with: CKError(.networkFailure))
        await rig.app.deletion.confirmAndRun()
        rig.alertStore.settingsRecordToReturn = CloudRecords.record(AlertSettings(weeklyDeficitPoints: 20, updatedAt: t0 + 10))
        await rig.app.alerts.refresh()
        #expect(rig.app.alerts.settings.weeklyDeficitPoints == 20)
        rig.alertStore.settingsRecordToReturn = nil
        await rig.app.alerts.refresh()
        await rig.makeApp().alerts.refresh()
        #expect(rig.alertStore.saveAttempts == 0)
    }

    @Test func anEditWaitingToBeSavedIsNotUploaded() async throws {
        let rig = try DeletionRig(saveDelay: .milliseconds(50))
        #expect(await rig.app.deletion.confirm())
        rig.app.alerts.update { $0.weeklyDeficitPoints = 9 }
        await rig.app.deletion.run()
        try await Task.sleep(for: .milliseconds(120))
        #expect(rig.alertStore.saveAttempts == 0)
        #expect(!rig.app.alerts.hasUnsavedChanges)
    }

    @Test func aRefreshAlreadyRunningBringsNothingBack() async throws {
        let rig = try DeletionRig()
        rig.alertStore.settingsRecordToReturn = CloudRecords.record(AlertSettings(weeklyDeficitPoints: 20, updatedAt: t0 + 10))
        rig.alertStore.seed(DeletionRig.alert)
        rig.alertStore.suspendFetches()
        let refresh = Task { await rig.app.alerts.refresh() }
        await rig.alertStore.waitUntilFetchSuspended()

        await rig.app.deletion.confirmAndRun()
        rig.alertStore.resumeFetches()
        await refresh.value
        rig.alertStore.settingsRecordToReturn = nil

        #expect(try rig.cachedRows() == 0)
        #expect(rig.app.alerts.settings == .defaults)
        await rig.app.alerts.refresh()
        #expect(rig.alertStore.saveAttempts == 0)
    }

    @Test func blocksEditsAndRequestsWhileDeleting() async throws {
        let rig = try DeletionRig()
        rig.erase.holdDeletes()
        let run = Task { await rig.app.deletion.confirmAndRun() }
        while !rig.erase.isHolding { await Task.yield() }

        await rig.app.alerts.refresh()
        rig.app.alerts.update { $0.weeklyDeficitPoints = 9 }
        await rig.app.alerts.flushPendingSave()
        await rig.app.remote.syncNow()
        await rig.app.remote.registerDevice(DeletionRig.device(at: 7_200))
        await rig.app.deletion.confirmAndRun()
        #expect(rig.app.deletion.state == .deleting)

        rig.erase.releaseDeletes()
        await run.value
        #expect(rig.app.deletion.state == .deleted)
        #expect(rig.alertStore.saveAttempts == 0)
        #expect(await rig.remoteStore.saved.isEmpty)
    }

    @Test func offlineChangesNothing() async throws {
        let rig = try DeletionRig(saveDelay: .never)
        rig.app.alerts.update { $0.weeklyDeficitPoints = 9 }
        rig.erase.failLists(with: CKError(.networkUnavailable))
        await rig.app.deletion.confirmAndRun()

        #expect(rig.app.deletion.state == .failed(.notStarted))
        #expect(rig.erase.deleted.isEmpty)
        #expect(try rig.cachedRows() == 7)
        await rig.app.alerts.flushPendingSave()
        #expect(rig.alertStore.savedSettings.map(\.weeklyDeficitPoints) == [9])
        await rig.app.remote.registerDevice(DeletionRig.device(at: 7_200))
        #expect(await rig.remoteStore.saved.count == 1)
    }

    @Test func aPartialDeletionSaysSoAndCanBeFinished() async throws {
        let rig = try DeletionRig()
        rig.erase.failDeletes(with: CKError(.networkFailure))
        await rig.app.deletion.confirmAndRun()
        #expect(rig.app.deletion.state == .failed(.unfinished))

        let reopened = rig.makeApp()
        await reopened.deletion.checkAccount()
        #expect(reopened.deletion.state == .failed(.unfinished))
        await rig.open(reopened, at: 7_200)
        #expect(rig.alertStore.saveAttempts == 0)
        #expect(await rig.remoteStore.saved.isEmpty)

        rig.erase.failLists(with: CKError(.networkUnavailable))
        await reopened.deletion.confirmAndRun()
        #expect(reopened.deletion.state == .failed(.unfinished))

        rig.erase.failLists(with: nil)
        rig.erase.failDeletes(with: nil)
        await reopened.deletion.confirmAndRun()
        #expect(reopened.deletion.state == .deleted)
        #expect(try rig.cachedRows() == 0)
        let last = rig.makeApp()
        await last.deletion.checkAccount()
        #expect(last.deletion.state == .idle)
    }

    @Test func aMacStillPublishingIsNotASuccess() async throws {
        let rig = try DeletionRig()
        rig.erase.keepRepublishing()
        await rig.app.deletion.confirmAndRun()
        #expect(rig.app.deletion.state == .failed(.recordsLeft))
    }

    @Test func sampleDataHasNoDeletion() throws {
        #expect(try AppSession.demo(now: t0).deletion == nil)
    }

    @Test func theSetupGuideComesBack() throws {
        let defaults = try #require(UserDefaults(suiteName: "CloudDataDeletionTests-\(UUID())"))
        let progress = SetupProgress(defaults: defaults)
        progress.recordCompletion(if: true)
        progress.reset()
        #expect(!progress.setupCompleted)
        #expect(!SetupProgress(defaults: defaults).setupCompleted)
        progress.recordCompletion(if: true)
        #expect(progress.setupCompleted)
    }
}
