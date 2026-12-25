import AppKit
import CryptoKit
import Sparkle

final class Driver: NSObject, SPUUserDriver, SPUUpdaterDelegate {
    var log: [String] = []

    func finish() -> Never {
        print(log.joined(separator: " "))
        exit(0)
    }

    func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
        reply(SUUpdatePermissionResponse(automaticUpdateChecks: false, sendSystemProfile: false))
    }

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {}

    func showUpdateFound(with item: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) {
        log.append("found:\(item.versionString)")
        reply(.install)
    }

    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}

    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: any Error) {}

    func showUpdateNotFoundWithError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        let reason = (error as NSError).userInfo[SPUNoUpdateFoundReasonKey] as? NSNumber
        log.append("none:\(reason?.intValue ?? -1)")
        acknowledgement()
    }

    func showUpdaterError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        var codes: [String] = []
        var next: NSError? = error as NSError
        while let current = next {
            codes.append("\(current.domain == SUSparkleErrorDomain ? "" : current.domain + "/")\(current.code)")
            next = current.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        log.append("error:\(codes.joined(separator: ","))")
        acknowledgement()
    }

    func showDownloadInitiated(cancellation: @escaping () -> Void) {}

    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {}

    func showDownloadDidReceiveData(ofLength length: UInt64) {}

    func showDownloadDidStartExtractingUpdate() {}

    func showExtractionReceivedProgress(_ progress: Double) {}

    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        reply(.install)
    }

    func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool, retryTerminatingApplication: @escaping () -> Void) {}

    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) {
        log.append("installed")
        acknowledgement()
    }

    func dismissUpdateInstallation() {}

    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: (any Error)?) {
        finish()
    }
}

let arguments = CommandLine.arguments
if arguments[1] == "keygen" {
    let key = Curve25519.Signing.PrivateKey()
    try Data(key.rawRepresentation.base64EncodedString().utf8).write(to: URL(filePath: arguments[2]))
    print(key.publicKey.rawRepresentation.base64EncodedString())
    exit(0)
}
HTTPCookieStorage.shared.cookieAcceptPolicy = .never
let driver = Driver()
let host = Bundle(path: arguments[1])!
let updater = SPUUpdater(hostBundle: host, applicationBundle: host, userDriver: driver, delegate: driver)
do {
    try updater.start()
    updater.checkForUpdates()
} catch {
    driver.log.append("start:\((error as NSError).code)")
    driver.finish()
}
DispatchQueue.main.asyncAfter(deadline: .now() + 45) {
    driver.log.append("timeout")
    driver.finish()
}
NSApplication.shared.setActivationPolicy(.prohibited)
NSApplication.shared.run()
