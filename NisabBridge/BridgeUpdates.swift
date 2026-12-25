import AppKit
import NisabCore
import os
import Sparkle

@Observable
@MainActor
final class BridgeUpdates {
    static let windowID = "update"

    let flow = BridgeUpdateFlow()
    private(set) var checksAutomatically = false
    private(set) var installsUpdates = false

    @ObservationIgnored var showSetup: () -> Void = {}
    @ObservationIgnored private let bridge: BridgeModel
    @ObservationIgnored private let inApplications: Bool
    @ObservationIgnored private let checker = BridgeUpdateChecker()
    @ObservationIgnored private var updater: SPUUpdater?
    @ObservationIgnored private var driver: UpdateDriver?
    @ObservationIgnored private var manualCheck: Task<Void, Never>?
    @ObservationIgnored private var installerRetries = 0
    @ObservationIgnored private let logger = Logger(subsystem: "com.SamuraiStudios.NisabBridge", category: "updates")

    init(bridge: BridgeModel, inApplications: Bool) {
        self.bridge = bridge
        self.inApplications = inApplications
    }

    func start() {
        #if !DEBUG
        guard updater == nil, inApplications, BridgeUpdateSource.canInstall(info: Bundle.main.infoDictionary ?? [:]) else { return }
        HTTPCookieStorage.shared.cookieAcceptPolicy = .never
        let driver = UpdateDriver(flow: flow, owner: self)
        let updater = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: driver, delegate: driver)
        do {
            try updater.start()
        } catch {
            logger.error("The updater did not start: \(error.localizedDescription, privacy: .public)")
            return
        }
        self.driver = driver
        self.updater = updater
        installsUpdates = true
        checksAutomatically = updater.automaticallyChecksForUpdates
        #endif
    }

    func check() {
        guard !flow.isBusy else { return flow.reveal() }
        guard inApplications else { return flow.finish(.notInApplications) }
        guard let updater else { return checkByHand() }
        startCheck(updater)
    }

    func retry() {
        installerRetries = 0
        guard let updater, updater.sessionInProgress else {
            flow.close()
            return check()
        }
        flow.retry()
    }

    func setChecksAutomatically(_ enabled: Bool) {
        updater?.automaticallyChecksForUpdates = enabled
        checksAutomatically = enabled
    }

    func open(_ page: URL) {
        NSWorkspace.shared.open(page)
        flow.close()
    }

    func openSetup() {
        flow.close()
        showSetup()
    }

    fileprivate func cycleFinished() {
        bridge.resumeSyncing()
        if !flow.checksNext { installerRetries = 0 }
        startNextCheck()
    }

    fileprivate func startNextCheck() {
        guard flow.checksNext, let updater else { return }
        startCheck(updater)
    }

    fileprivate func waitForOldInstaller(then retry: @escaping () -> Void) -> Bool {
        guard installerRetries < 3 else { return false }
        installerRetries += 1
        flow.checkNext()
        Task {
            try? await Task.sleep(for: .seconds(1))
            retry()
        }
        return true
    }

    fileprivate func syncAgain() {
        bridge.resumeSyncing()
    }

    fileprivate func finishSync() async {
        flow.finishSync()
        let finished = await bridge.pauseSyncing()
        for window in NSApplication.shared.windows { window.preventsApplicationTerminationWhenModal = false }
        logger.notice("Restarting for an update, sync \(finished ? "finished" : "cut off", privacy: .public)")
    }

    private func startCheck(_ updater: SPUUpdater) {
        guard !updater.sessionInProgress else { return flow.checkNext() }
        flow.check()
        updater.checkForUpdates()
    }

    private func checkByHand() {
        flow.check { [weak self] in self?.manualCheck?.cancel() }
        manualCheck = Task {
            let result = await checker.check(runningVersion: BridgeVersion.current)
            guard !Task.isCancelled else { return }
            switch result {
            case .upToDate: flow.finish(.upToDate)
            case .available(let version, let page): flow.finish(.availableOnPage(version: version, page: page))
            case .noRelease: flow.finish(.noRelease)
            case .failed(let detail): flow.finish(.failed(.check, detail: detail))
            }
        }
    }
}

@MainActor
private final class UpdateDriver: NSObject, SPUUserDriver, SPUUpdaterDelegate {
    private let flow: BridgeUpdateFlow
    private weak var owner: BridgeUpdates?

    init(flow: BridgeUpdateFlow, owner: BridgeUpdates) {
        self.flow = flow
        self.owner = owner
    }

    func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
        reply(SUUpdatePermissionResponse(automaticUpdateChecks: true, sendSystemProfile: false))
    }

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
        guard flow.step == .checking else { return cancellation() }
        flow.check(cancel: cancellation)
    }

    func showUpdateFound(with item: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) {
        if state.userInitiated, !flow.isBusy { return reply(.dismiss) }
        let page = item.isInformationOnlyUpdate ? item.infoURL ?? BridgeUpdateSource.releasePage : nil
        let answer: (BridgeUpdateFlow.Choice) -> Void = { choice in
            switch choice {
            case .install: reply(.install)
            case .later: reply(.dismiss)
            case .skip: reply(.skip)
            }
        }
        if state.stage == .installing {
            flow.ready(item.displayVersionString, reply: answer)
        } else {
            flow.found(item.displayVersionString, page: page, userInitiated: state.userInitiated, reply: answer)
        }
    }

    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}

    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: any Error) {}

    func showUpdateNotFoundWithError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        guard flow.isBusy else { return acknowledgement() }
        let info = (error as NSError).userInfo
        let reason = (info[SPUNoUpdateFoundReasonKey] as? NSNumber).flatMap { SPUNoUpdateFoundReason(rawValue: $0.int32Value) }
        if reason == .systemIsTooOld, let item = info[SPULatestAppcastItemFoundKey] as? SUAppcastItem,
           let minimum = item.minimumSystemVersion {
            flow.finish(.needsNewerMacOS(version: item.displayVersionString, minimum: minimum), acknowledge: acknowledgement)
        } else {
            flow.finish(.upToDate, acknowledge: acknowledgement)
        }
    }

    func showUpdaterError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        owner?.syncAgain()
        guard flow.isBusy else { return acknowledgement() }
        if (error as NSError).code == Int(SUError.resumeAppcastError.rawValue), owner?.waitForOldInstaller(then: acknowledgement) == true { return }
        flow.fail(error, acknowledge: acknowledgement)
    }

    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        flow.downloadStarted(cancel: cancellation)
    }

    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {
        flow.downloadExpects(expectedContentLength)
    }

    func showDownloadDidReceiveData(ofLength length: UInt64) {
        flow.downloadReceived(length)
    }

    func showDownloadDidStartExtractingUpdate() {
        flow.prepare()
    }

    func showExtractionReceivedProgress(_ progress: Double) {}

    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        flow.ready { _ in reply(.install) }
    }

    func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool, retryTerminatingApplication: @escaping () -> Void) {
        flow.install()
    }

    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) {
        acknowledgement()
    }

    func dismissUpdateInstallation() {
        flow.dismissed()
    }

    func showUpdateInFocus() {
        flow.reveal()
    }

    func updater(
        _ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem, untilInvokingBlock installHandler: @escaping () -> Void
    ) -> Bool {
        guard let owner else { return false }
        Task {
            await owner.finishSync()
            installHandler()
        }
        return true
    }

    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: (any Error)?) {
        owner?.cycleFinished()
    }

    func updater(_ updater: SPUUpdater, willScheduleUpdateCheckAfterDelay delay: TimeInterval) {
        owner?.startNextCheck()
    }
}
