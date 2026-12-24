#if os(macOS)
import CloudKit
import Foundation
import Testing
@testable import NisabCore

@Suite struct MacSetupInputsTests {
    @Test(arguments: [
        (CKAccountStatus.available, Optional(true)), (.noAccount, false), (.restricted, false),
        (.couldNotDetermine, nil), (.temporarilyUnavailable, nil), (nil, nil),
    ] as [(CKAccountStatus?, Bool?)])
    func iCloud(status: CKAccountStatus?, expected: Bool?) {
        #expect(MacSetupInputs.iCloudAvailable(status) == expected)
    }

    @Test(arguments: [
        ("[]", true, MacSetup.CodexReading.unknown),
        (#"[{"provider":"claude","usage":{"primary":{"usedPercent":10}}}]"#, true, .unknown),
        (#"[{"provider":"codex","usage":{"primary":{"usedPercent":10}}}]"#, true, .healthy),
        (#"[{"provider":"codex","usage":{"primary":{"usedPercent":10}}}]"#, false, .unknown),
        (#"[{"provider":"codex","error":{"message":"Signed out"}}]"#, true, .failed),
        (#"[{"provider":"codex","error":{"message":"Signed out"}}]"#, false, .failed),
    ])
    func codex(json: String, published: Bool, expected: MacSetup.CodexReading) throws {
        let providers = try CodexBarUsageDecoder.decode(Data(json.utf8))
        #expect(MacSetupInputs.codexReading(providers: providers, published: published) == expected)
    }

    @Test func installOutcomes() {
        #expect(MacSetupInputs.installFailure(CancellationError(), codexBarFound: false) == .idle)
        #expect(MacSetupInputs.installFailure(InstallError.alreadyInstalled, codexBarFound: true) == .idle)
        #expect(MacSetupInputs.installFailure(InstallError.alreadyInstalled, codexBarFound: false) == .failed(SetupText.codexBarUnavailable))
        #expect(MacSetupInputs.installFailure(InstallError.offline, codexBarFound: false) == .failed(InstallError.offline.message))
        #expect(MacSetupInputs.installFailure(CocoaError(.fileReadUnknown), codexBarFound: false) == .failed(SetupText.codexBarInstallFailed))
    }

    @Test func launchDecision() {
        #expect(MacSetupInputs.setupCompleted(stored: true) { throw CocoaError(.fileReadUnknown) })
        #expect(MacSetupInputs.setupCompleted(stored: nil) { WatcherState(cliVersion: "1") })
        #expect(!MacSetupInputs.setupCompleted(stored: false) { WatcherState(cliVersion: "1") })
        #expect(!MacSetupInputs.setupCompleted(stored: nil) { WatcherState() })
        #expect(!MacSetupInputs.setupCompleted(stored: nil) { nil })
        #expect(!MacSetupInputs.setupCompleted(stored: nil) { throw CocoaError(.fileReadUnknown) })
    }
}
#endif
