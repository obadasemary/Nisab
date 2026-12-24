import AppKit
import CloudKit
import NisabCore
import Observation

@Observable
@MainActor
final class SetupModel {
    let inApplications: Bool
    private(set) var completed: Bool
    private var iCloudAvailable: Bool?
    private var isCheckingICloud = false
    private var codexBarFound = false
    private var install = MacSetup.InstallProgress.idle
    private var checkExistingCodexBar = false
    private var moving = false
    private var moveMessage: String?

    @ObservationIgnored private let bridge: BridgeModel
    @ObservationIgnored private let relocator: AppRelocator
    @ObservationIgnored private let installer = CodexBarInstaller()
    @ObservationIgnored private let locator = CodexBarLocator()
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var installID: UUID?
    @ObservationIgnored private var accountCheck: Task<Void, Never>?

    init(bridge: BridgeModel, relocator: AppRelocator, inApplications: Bool, completed: Bool, defaults: UserDefaults = .standard) {
        self.bridge = bridge
        self.relocator = relocator
        self.inApplications = inApplications
        self.completed = completed
        self.defaults = defaults
        if inApplications, !completed { codexBarFound = locator.locate() != nil }
        if inApplications { bridge.onHealthyReading = { [weak self] in self?.recordCompletion() } }
    }

    var checklist: MacSetup {
        MacSetup(
            inApplications: inApplications, iCloudAvailable: iCloudAvailable, codexBarFound: codexBarFound,
            install: install, codex: bridge.isCheckingCodex ? .unknown : bridge.codexReading
        )
    }

    var rows: [MacSetup.Row] {
        checklist.steps.map { row in
            guard case .waiting = row.state else {
                return MacSetup.Row(step: row.step, state: state(for: row))
            }
            return row
        }
    }

    func refresh() {
        guard inApplications else { return }
        refreshCodexBar()
        accountCheck?.cancel()
        isCheckingICloud = true
        accountCheck = Task {
            let status = try? await CKContainer(identifier: CloudRecords.container).accountStatus()
            guard !Task.isCancelled else { return }
            let available = MacSetupInputs.iCloudAvailable(status)
            let needsReading = available == true && iCloudAvailable != true
                && codexBarFound && bridge.hasCheckedCodex && bridge.codexReading != .healthy
            iCloudAvailable = available
            isCheckingICloud = false
            if needsReading { await bridge.syncForSetup() }
        }
    }

    func refreshCodexBar() {
        guard inApplications, installID == nil else { return }
        let wasFound = codexBarFound
        codexBarFound = locator.locate() != nil
        if !wasFound, codexBarFound, iCloudAvailable == true, bridge.hasCheckedCodex, bridge.codexReading != .healthy {
            Task { await bridge.syncForSetup() }
        }
    }

    private func recordCompletion() {
        guard !completed else { return }
        completed = true
        defaults.set(true, forKey: "setupCompleted")
    }

    func perform(_ step: MacSetup.Step) {
        guard rows.contains(where: { $0.step == step && $0.state.hasAction }) else { return }
        switch step {
        case .applications:
            moving = true
            Task { await moveToApplications() }
        case .iCloud:
            guard iCloudAvailable == false else { return refresh() }
            if let url = URL(string: "x-apple.systempreferences:com.apple.systempreferences.AppleIDSettings") {
                NSWorkspace.shared.open(url)
            }
        case .codexBar:
            handleCodexBarAction()
        case .codex:
            Task { await bridge.syncForSetup() }
        }
    }

    private func state(for row: MacSetup.Row) -> MacSetup.State {
        switch row.step {
        case .applications:
            if moving { return .working(nil) }
            if let moveMessage { return .needsAction(message: moveMessage, button: SetupText.tryAgain) }
        case .codexBar:
            if !codexBarFound, checkExistingCodexBar {
                return .needsAction(message: SetupText.codexBarUnavailable, button: SetupText.checkAgain)
            }
        case .codex:
            if !bridge.isCheckingCodex, bridge.hasCheckedCodex, bridge.codexReading == .unknown {
                return .needsAction(message: SetupText.codexReadingUnavailable, button: SetupText.checkAgain)
            }
        case .iCloud:
            if iCloudAvailable == nil, !isCheckingICloud {
                return .needsAction(message: SetupText.iCloudUnavailable, button: SetupText.checkAgain)
            }
        }
        return row.state
    }

    private func handleCodexBarAction() {
        guard installID == nil else { return }
        codexBarFound = locator.locate() != nil
        if codexBarFound {
            Task { await bridge.syncForSetup() }
            return
        }
        let id = UUID()
        installID = id
        install = .running(0)
        if checkExistingCodexBar {
            checkExistingCodexBar = false
            Task { await recheckCodexBar() }
        } else {
            Task { await installCodexBar(id: id) }
        }
    }

    private func recheckCodexBar() async {
        let exists = await installer.hasExistingInstallation()
        codexBarFound = locator.locate() != nil
        checkExistingCodexBar = exists && !codexBarFound
        install = .idle
        installID = nil
        if codexBarFound { await bridge.syncForSetup() }
    }

    private func installCodexBar(id: UUID) async {
        defer { installID = nil }
        do {
            let app = try await installer.install { [weak self] fraction in
                Task { @MainActor in
                    guard let self, self.installID == id, case .running(let current) = self.install else { return }
                    self.install = .running(max(current, fraction))
                }
            }
            _ = try? await NSWorkspace.shared.openApplication(at: app, configuration: .init())
            codexBarFound = locator.locate() != nil
            checkExistingCodexBar = !codexBarFound
            install = .idle
            await bridge.syncForSetup()
        } catch {
            codexBarFound = locator.locate() != nil
            checkExistingCodexBar = error as? InstallError == .alreadyInstalled && !codexBarFound
            install = MacSetupInputs.installFailure(error, codexBarFound: codexBarFound)
            if codexBarFound { await bridge.syncForSetup() }
        }
    }

    private func moveToApplications() async {
        defer { moving = false }
        do {
            try await relocator.relocate(Bundle.main.bundleURL)
            NSApplication.shared.terminate(nil)
        } catch is CancellationError {
            moveMessage = nil
        } catch {
            moveMessage = switch error as? AppRelocationError {
            case .occupied: SetupText.moveBlocked
            case .appStillRunning: SetupText.quitOlderBridge
            case .couldNotRestore: SetupText.restoreBridgeFailed
            default: SetupText.moveFailed
            }
        }
    }
}

private extension MacSetup.State {
    var hasAction: Bool {
        if case .needsAction = self { return true }
        return false
    }
}
