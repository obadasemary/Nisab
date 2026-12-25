import CloudKit
import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor @Suite(.endsAHang)
struct DeletionAccountTests {
    private static func unfinishedRig() async throws -> DeletionRig {
        let rig = try DeletionRig()
        rig.erase.failDeletes(with: CKError(.networkFailure))
        await rig.app.deletion.confirmAndRun()
        #expect(rig.app.deletion.state == .failed(.unfinished))
        rig.erase.failDeletes(with: nil)
        return rig
    }

    @Test(arguments: [false, true])
    func onlyTheAccountThatStartedSeesTheUnfinishedDeletion(reopens: Bool) async throws {
        let rig = try await Self.unfinishedRig()
        rig.account.signIn("B")
        let app = reopens ? rig.makeApp() : rig.app!
        await app.deletion.checkAccount()
        #expect(app.deletion.state == .idle)

        rig.account.signIn("A")
        await app.deletion.checkAccount()
        #expect(app.deletion.state == .failed(.unfinished))
    }

    @Test func anotherAccountWorksNormally() async throws {
        let rig = try await Self.unfinishedRig()
        await rig.open(rig.app, at: 7_200)
        #expect(await rig.remoteStore.saved.isEmpty)

        rig.account.signIn("B")
        let round = rig.app.deletion.uploadRound
        await rig.open(rig.app, at: 7_200)
        #expect(rig.app.deletion.uploadRound == round + 1)
        #expect(await rig.remoteStore.saved.count == 1)
    }

    @Test func anotherAccountCanDeleteItsOwnData() async throws {
        let rig = try await Self.unfinishedRig()
        rig.account.signIn("B")
        await rig.app.deletion.checkAccount()
        await rig.app.deletion.confirmAndRun()
        #expect(rig.app.deletion.state == .deleted)
        #expect(rig.otherErase.names.isEmpty)
        #expect(!rig.erase.names.isEmpty)

        rig.account.signIn("A")
        await rig.app.deletion.checkAccount()
        #expect(rig.app.deletion.state == .failed(.unfinished))
        await rig.app.deletion.confirmAndRun()
        #expect(rig.app.deletion.state == .deleted)
        #expect(rig.erase.names.isEmpty)
    }

    @Test func aSwitchDuringTheDeletionStopsIt() async throws {
        let rig = try DeletionRig(names: Set((0..<150).map { "history-\($0)" }))
        rig.erase.holdDeletes()
        let run = Task { await rig.app.deletion.confirmAndRun() }
        while !rig.erase.isHolding { await Task.yield() }
        rig.account.signIn("B")
        rig.erase.releaseDeletes()
        await run.value

        #expect(rig.app.deletion.state == .idle)
        #expect(rig.otherErase.deleted.isEmpty)
        #expect(rig.otherErase.names.count == 3)
        #expect(rig.erase.names.count == 50)

        rig.account.signIn("A")
        await rig.app.deletion.checkAccount()
        #expect(rig.app.deletion.state == .failed(.unfinished))
    }

    @Test func signingOutDuringTheDeletionStopsIt() async throws {
        let rig = try DeletionRig(names: Set((0..<150).map { "history-\($0)" }))
        rig.erase.holdDeletes()
        let run = Task { await rig.app.deletion.confirmAndRun() }
        while !rig.erase.isHolding { await Task.yield() }
        rig.account.signIn(nil)
        rig.erase.releaseDeletes()
        await run.value
        #expect(rig.app.deletion.state == .failed(.unfinished))
        #expect(rig.erase.names.count == 50)
    }

    @Test func aConfirmationCountsOnlyForItsAccount() async throws {
        let rig = try DeletionRig()
        #expect(await rig.app.deletion.confirm())
        rig.account.signIn("B")
        await rig.app.deletion.run()
        #expect(rig.app.deletion.state == .failed(.notStarted))
        #expect(rig.otherErase.deleted.isEmpty)
        #expect(rig.erase.deleted.isEmpty)
        #expect(try rig.cachedRows() == 7)

        await rig.app.deletion.confirmAndRun()
        #expect(rig.app.deletion.state == .deleted)
    }

    @Test func nothingRunsWithoutAConfirmation() async throws {
        let rig = try DeletionRig()
        await rig.app.deletion.run()
        #expect(rig.app.deletion.state == .idle)
        #expect(rig.erase.listCount == 0)

        await rig.app.deletion.confirmAndRun()
        let lists = rig.erase.listCount
        await rig.app.deletion.run()
        #expect(rig.erase.listCount == lists)
    }

    @Test func anUnknownAccountIsNotAskedToConfirm() async throws {
        let rig = try DeletionRig()
        rig.account.signIn(nil)
        #expect(await !rig.app.deletion.confirm())
        #expect(rig.app.deletion.state == .failed(.notStarted))
    }

    @Test(arguments: ["B", nil])
    func theSuccessMessageBelongsToItsAccount(next: String?) async throws {
        let rig = try DeletionRig()
        await rig.app.deletion.confirmAndRun()
        #expect(rig.app.deletion.state == .deleted)
        rig.account.signIn(next)
        await rig.app.deletion.checkAccount()
        #expect(rig.app.deletion.state == .idle)
    }

    @Test func theSuccessMessageComesBackToItsAccount() async throws {
        let rig = try DeletionRig()
        await rig.app.deletion.confirmAndRun()
        rig.account.signIn(nil)
        await rig.app.deletion.checkAccount()
        await rig.app.deletion.checkAccount()
        #expect(rig.app.deletion.state == .idle)
        rig.account.signIn("A")
        await rig.app.deletion.checkAccount()
        #expect(rig.app.deletion.state == .deleted)

        rig.account.signIn(nil)
        await rig.app.deletion.checkAccount()
        rig.account.signIn("B")
        await rig.app.deletion.checkAccount()
        #expect(rig.app.deletion.state == .idle)
    }

    @Test func anOldSuccessNeverReplacesANewerFailure() async throws {
        let rig = try DeletionRig()
        await rig.app.deletion.confirmAndRun()
        rig.account.signIn(nil)
        await rig.app.deletion.checkAccount()
        #expect(await !rig.app.deletion.confirm())
        rig.account.signIn("A")
        await rig.app.deletion.checkAccount()
        #expect(rig.app.deletion.state == .failed(.notStarted))
    }

    @Test func aCheckDuringTheDeletionCountsAtItsEnd() async throws {
        let rig = try DeletionRig(names: Set((0..<150).map { "history-\($0)" }))
        rig.erase.holdDeletes()
        let run = Task { await rig.app.deletion.confirmAndRun() }
        while !rig.erase.isHolding { await Task.yield() }
        rig.account.signIn(nil)
        await rig.app.deletion.checkAccount()
        #expect(rig.app.deletion.state == .deleting)
        rig.erase.releaseDeletes()
        await run.value
        #expect(rig.app.deletion.state == .idle)

        rig.account.signIn("A")
        await rig.app.deletion.checkAccount()
        #expect(rig.app.deletion.state == .failed(.unfinished))
    }

    @Test func theMessageHidesWhileTheAccountIsUnknown() async throws {
        let rig = try await Self.unfinishedRig()
        rig.account.signIn(nil)
        await rig.app.deletion.checkAccount()
        #expect(rig.app.deletion.state == .idle)

        rig.account.signIn("A")
        await rig.app.deletion.checkAccount()
        #expect(rig.app.deletion.state == .failed(.unfinished))
    }

    @Test func tryingAgainNeverDeletesAnotherAccount() async throws {
        let rig = try await Self.unfinishedRig()
        rig.account.signIn("B")
        #expect(await !rig.app.deletion.confirm())
        #expect(rig.app.deletion.state == .idle)
        #expect(rig.otherErase.deleted.isEmpty)

        await rig.app.deletion.confirmAndRun()
        #expect(rig.app.deletion.state == .deleted)
        #expect(rig.otherErase.names.isEmpty)
    }

    @Test func anUnknownAccountDeletesNothing() async throws {
        let rig = try DeletionRig()
        rig.account.signIn(nil)
        await rig.app.deletion.confirmAndRun()
        #expect(rig.app.deletion.state == .failed(.notStarted))
        #expect(rig.erase.listCount == 0)
        #expect(rig.erase.deleted.isEmpty)
        #expect(try rig.cachedRows() == 7)
    }

    @Test func anUnknownAccountNeitherShowsNorUploadsAnything() async throws {
        let rig = try await Self.unfinishedRig()
        rig.account.signIn(nil)
        let app = rig.makeApp()
        await rig.open(app, at: 7_200)
        #expect(app.deletion.state == .idle)
        #expect(await rig.remoteStore.saved.isEmpty)
        #expect(rig.alertStore.saveAttempts == 0)
    }

    @Test func aMacOfAnotherAccountDoesNotCount() async throws {
        let rig = try DeletionRig()
        await rig.app.deletion.confirmAndRun()
        rig.account.signIn("B")
        rig.cloud.seed(CloudRecords.record(DeletionRig.heartbeat(at: .now)))
        await rig.app.snapshots.refresh()
        #expect(rig.app.snapshots.heartbeat != nil)

        rig.account.signIn("A")
        await rig.app.remote.registerDevice(DeletionRig.device(at: 7_200))
        #expect(await rig.remoteStore.saved.isEmpty)
    }

    @Test(arguments: [false, true])
    func aSlowCheckForAMacLeavesANewerDeletionAlone(newerFinishes: Bool) async throws {
        let rig = try DeletionRig()
        let log = rig.app.log
        log.start("A", names: ["old"])
        log.finish("A")
        let gate = Gate()
        let check = Task { await log.allowsUploads { await gate.pass(); return true } }
        await gate.waitUntilReached()
        log.start("A", names: ["new"])
        if newerFinishes { log.finish("A") }
        await gate.open()

        #expect(await check.value == false)
        #expect(log.mark(for: "A") == (newerFinishes ? .finished : .started))
        #expect(log.names(for: "A") == (newerFinishes ? [] : ["new"]))
    }

    @Test func theAccountIsNotStoredInPlainText() async throws {
        let rig = try DeletionRig()
        rig.account.signIn("_private-user-name")
        let log = DeletionLog(defaults: rig.defaults) { "_private-user-name" }
        log.start("_private-user-name", names: ["alert-1"])
        let data = try #require(rig.defaults.data(forKey: DeletionLog.key))
        let text = try #require(String(bytes: data, encoding: .utf8))
        #expect(!text.contains("private-user-name"))
        #expect(DeletionLog(defaults: rig.defaults) { "" }.names(for: "_private-user-name") == ["alert-1"])
    }
}
