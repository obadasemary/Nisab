import CloudKit
import Foundation
import Testing
@testable import Nisab

@MainActor @Suite(.endsAHang)
struct OverlappingCheckTests {
    private let rig: DeletionRig
    private let app: DeletionRig.App
    private let gate = Gate()

    init() async throws {
        rig = try DeletionRig()
        rig.erase.failDeletes(with: CKError(.networkFailure))
        await rig.app.deletion.confirmAndRun()
        #expect(rig.app.deletion.state == .failed(.unfinished))
        rig.erase.failDeletes(with: nil)
        app = rig.makeApp()
    }

    private func startSlowCheck() async -> Task<Void, Never> {
        rig.account.holdNextAnswer(at: gate)
        let check = Task { await app.deletion.checkAccount() }
        await gate.waitUntilReached()
        return check
    }

    @Test func aSlowCheckDoesNotShowTheMessageToTheNextAccount() async {
        let slow = await startSlowCheck()
        rig.account.signIn("B")
        await app.deletion.checkAccount()
        let round = app.deletion.uploadRound
        await gate.open()
        await slow.value
        #expect(app.deletion.state == .idle)
        #expect(app.deletion.uploadRound == round)
    }

    @Test func aSlowCheckDoesNotHideTheMessageFromItsAccount() async {
        rig.account.signIn("B")
        let slow = await startSlowCheck()
        rig.account.signIn("A")
        await app.deletion.checkAccount()
        await gate.open()
        await slow.value
        #expect(app.deletion.state == .failed(.unfinished))
    }

    @Test func aSlowCheckDoesNotReplaceTheResultOfANewerDeletion() async {
        let slow = await startSlowCheck()
        rig.account.signIn("B")
        await app.deletion.confirmAndRun()
        #expect(app.deletion.state == .deleted)
        await gate.open()
        await slow.value
        #expect(app.deletion.state == .deleted)
    }

    @Test func aSlowCheckDoesNotReplaceANewerFailedLookup() async {
        let slow = await startSlowCheck()
        rig.account.signIn(nil)
        #expect(await !app.deletion.confirm())
        await gate.open()
        await slow.value
        #expect(app.deletion.state == .failed(.notStarted))
    }

    @Test func tryingAgainAfterASlowCheckNeverDeletesTheNextAccount() async {
        let slow = await startSlowCheck()
        rig.account.signIn("B")
        await gate.open()
        await slow.value
        #expect(app.deletion.state == .failed(.unfinished))
        #expect(await !app.deletion.confirm())
        await app.deletion.run()
        #expect(app.deletion.state == .idle)
        #expect(rig.otherErase.deleted.isEmpty)
        #expect(!rig.erase.names.isEmpty)
    }

    @Test func aFailedConfirmationKeepsANewerCheck() async {
        await app.deletion.checkAccount()
        rig.account.signIn(nil)
        let confirmGate = Gate()
        rig.account.holdNextAnswer(at: confirmGate)
        let confirmation = Task { await app.deletion.confirm() }
        await confirmGate.waitUntilReached()
        rig.account.signIn("B")
        let round = app.deletion.uploadRound
        let check = await startSlowCheck()
        await confirmGate.open()
        #expect(await !confirmation.value)
        await gate.open()
        await check.value
        #expect(app.deletion.state == .idle)
        #expect(app.deletion.uploadRound == round + 1)
    }

    @Test func aSlowCheckDoesNotShowTheMessageBehindTheNextAccountsDialog() async {
        let slow = await startSlowCheck()
        rig.account.signIn("B")
        #expect(await app.deletion.confirm())
        await gate.open()
        await slow.value
        #expect(app.deletion.state == .idle)
    }

    @Test func aConfirmationShowsWhatASlowCheckWouldHave() async {
        let slow = await startSlowCheck()
        #expect(await app.deletion.confirm())
        await gate.open()
        await slow.value
        #expect(app.deletion.state == .failed(.unfinished))
    }

    @Test func aSlowCheckThatAnswersDuringADeletionCountsAtItsEnd() async {
        let slow = await startSlowCheck()
        rig.erase.holdDeletes()
        let run = Task { await app.deletion.confirmAndRun() }
        while !rig.erase.isHolding { await Task.yield() }
        await gate.open()
        await slow.value
        #expect(app.deletion.state == .deleting)
        rig.account.signIn(nil)
        rig.erase.releaseDeletes()
        await run.value
        #expect(app.deletion.state == .idle)
        #expect(rig.otherErase.deleted.isEmpty)
    }
}
