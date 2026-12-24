import Testing
@testable import NisabCore

@Suite struct MacSetupTests {
    private func setup(
        inApplications: Bool = true,
        iCloudAvailable: Bool? = true,
        codexBarFound: Bool = true,
        install: MacSetup.InstallProgress = .idle,
        codex: MacSetup.CodexReading = .healthy
    ) -> MacSetup {
        MacSetup(inApplications: inApplications, iCloudAvailable: iCloudAvailable, codexBarFound: codexBarFound, install: install, codex: codex)
    }

    @Test func firstUnfinishedStepIsCurrentAndLaterStepsWait() {
        let setups = [
            setup(inApplications: false),
            setup(iCloudAvailable: false),
            setup(codexBarFound: false),
            setup(codex: .failed),
        ]
        for (index, value) in setups.enumerated() {
            #expect(value.steps.map(\.step) == [.applications, .iCloud, .codexBar, .codex])
            #expect(value.steps.map(\.id) == MacSetup.Step.allCases)
            #expect(value.current == MacSetup.Step.allCases[index])
            #expect(value.steps.prefix(index).allSatisfy { $0.state == .done })
            #expect(value.steps.dropFirst(index + 1).allSatisfy { $0.state == .waiting })
            #expect(!value.isComplete)
        }
    }

    @Test func moveToApplicationsNamesOneAction() {
        #expect(setup(inApplications: false).steps[0].state == .needsAction(
            message: "Move Nisab Bridge to your Applications folder", button: "Move and reopen"
        ))
    }

    @Test func unknownICloudIsNotDone() {
        let value = setup(iCloudAvailable: nil)
        #expect(value.current == .iCloud)
        #expect(value.steps[1].state == .working(nil))
        #expect(!value.isComplete)
    }

    @Test func unavailableICloudNamesOneAction() {
        #expect(setup(iCloudAvailable: false).steps[1].state == .needsAction(
            message: "Sign in to iCloud on this Mac, with the same account as your iPhone", button: "Open System Settings"
        ))
    }

    @Test func unknownCodexIsNotDone() {
        let value = setup(codex: .unknown)
        #expect(value.current == .codex)
        #expect(value.steps[3].state == .working(nil))
        #expect(!value.isComplete)
    }

    @Test func missingCodexBarOffersInstall() {
        #expect(setup(codexBarFound: false).steps[2].state == .needsAction(
            message: "Nisab reads your limits from CodexBar, a free app", button: "Install CodexBar"
        ))
    }

    @Test func installFailureShowsMessageAndRetry() {
        #expect(setup(codexBarFound: false, install: .failed("Check your internet connection and try again")).steps[2].state == .needsAction(
            message: "Check your internet connection and try again", button: "Try again"
        ))
    }

    @Test(arguments: [0.0, 0.5, 1.0]) func runningInstallShowsProgress(progress: Double) {
        let value = setup(codexBarFound: false, install: .running(progress))
        #expect(value.current == .codexBar)
        #expect(value.steps[2].state == .working(progress))
        #expect(value.steps[3].state == .waiting)
    }

    @Test(arguments: [MacSetup.InstallProgress.idle, .running(0.5), .failed("Failed")])
    func foundCodexBarOverridesInstallProgress(install: MacSetup.InstallProgress) {
        #expect(setup(install: install).steps[2].state == .done)
        #expect(setup(install: install).isComplete)
    }

    @Test func signedOutCodexNamesOneAction() {
        #expect(setup(codex: .failed).steps[3].state == .needsAction(message: "Open Codex on this Mac and sign in", button: "Check again"))
    }

    @Test func completeWhenAllDone() {
        let value = setup()
        #expect(value.steps.allSatisfy { $0.state == .done })
        #expect(value.current == nil)
        #expect(value.isComplete)
    }

    @Test func existingInstallSkipsSetup() {
        #expect(MacSetup.wasSetUpBefore(state: WatcherState(cliVersion: "0.87.0")))
        #expect(!MacSetup.wasSetUpBefore(state: nil))
        #expect(!MacSetup.wasSetUpBefore(state: WatcherState()))
    }
}
