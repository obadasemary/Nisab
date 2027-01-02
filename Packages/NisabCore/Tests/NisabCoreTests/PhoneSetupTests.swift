import Foundation
import Testing
@testable import NisabCore

@Suite struct PhoneSetupTests {
    private func heartbeat(lastError: String? = nil, cliVersion: String? = nil) -> Heartbeat {
        Heartbeat(lastSeenAt: .distantPast, macName: "Heartbeat Mac", helperVersion: "1", lastError: lastError, cliVersion: cliVersion)
    }

    private func snapshot(json: String = #"[{"provider":"codex","usage":{"primary":{"usedPercent":10}}}]"#) throws -> UsageSnapshot {
        try UsageSnapshot(generatedAt: .distantPast, cliVersion: "1", macName: "Snapshot Mac", usageJSON: Data(json.utf8))
    }

    @Test func nothingYet() {
        let value = PhoneSetup(heartbeat: nil, snapshot: nil)
        #expect(value.hint == .installBridge)
        #expect(!value.macFound)
        #expect(value.macName == nil)
        #expect(!value.codexBarReady)
        #expect(!value.firstReading)
        #expect(value.hint.text(locale: Locale(identifier: "en_US")) == "Install NisabBridge on your Mac. Use the same iCloud account on both devices.")
    }

    @Test func macWithoutCodexBar() {
        let value = PhoneSetup(heartbeat: heartbeat(lastError: HelperError.codexBarMissing.wireText, cliVersion: "1"), snapshot: nil)
        #expect(value.macFound)
        #expect(!value.codexBarReady)
        #expect(!value.firstReading)
        #expect(value.hint.text(locale: Locale(identifier: "en_US")) == "On your Mac, click Install CodexBar in NisabBridge.")
    }

    @Test(arguments: TranslatedLanguage.codes)
    func everyLanguageNamesTheHelperAsInEnglish(_ code: String) {
        for hint in [PhoneSetup.Hint.installBridge, .installCodexBar] {
            #expect(hint.text(locale: TranslatedLanguage.locale(code)).contains("NisabBridge"))
        }
    }

    @Test func codexSignedOut() throws {
        let value = PhoneSetup(heartbeat: nil, snapshot: try snapshot(json: #"[{"provider":"codex","error":{"message":"Signed out"}}]"#))
        #expect(value.macFound)
        #expect(value.codexBarReady)
        #expect(!value.firstReading)
        #expect(value.hint.text(locale: Locale(identifier: "en_US")) == "Open Codex on your Mac and sign in.")
    }

    @Test func healthyReading() throws {
        let value = PhoneSetup(heartbeat: heartbeat(cliVersion: "1"), snapshot: try snapshot())
        #expect(value.macFound)
        #expect(value.codexBarReady)
        #expect(value.firstReading)
        #expect(value.hint == .none)
    }

    @Test func heartbeatNameTakesPrecedence() throws {
        #expect(PhoneSetup(heartbeat: heartbeat(), snapshot: try snapshot()).macName == "Heartbeat Mac")
    }

    @Test func snapshotAloneFindsMacAndCodexBar() throws {
        let value = PhoneSetup(heartbeat: nil, snapshot: try snapshot())
        #expect(value.macName == "Snapshot Mac")
        #expect(value.macFound)
        #expect(value.codexBarReady)
        #expect(value.firstReading)
        #expect(value.hint == .none)
    }

    @Test func connectedMacWaitsForCodexBar() {
        let value = PhoneSetup(heartbeat: heartbeat(), snapshot: nil)
        #expect(value.macFound)
        #expect(value.macName == "Heartbeat Mac")
        #expect(!value.codexBarReady)
        #expect(!value.firstReading)
        #expect(value.hint.text(locale: Locale(identifier: "en_US")) == "Your Mac is connected. Waiting for CodexBar.")
    }

    @Test func cliVersionWaitsForFirstReading() {
        let value = PhoneSetup(heartbeat: heartbeat(cliVersion: "1"), snapshot: nil)
        #expect(value.codexBarReady)
        #expect(!value.firstReading)
        #expect(value.hint.text(locale: Locale(identifier: "en_US")) == "Almost there. Waiting for the first reading.")
    }

    @Test func missingCodexBarOverridesCachedHealthySnapshot() throws {
        let value = PhoneSetup(heartbeat: heartbeat(lastError: HelperError.codexBarMissing.wireText, cliVersion: "1"), snapshot: try snapshot())
        #expect(!value.codexBarReady)
        #expect(!value.firstReading)
        #expect(value.hint.text(locale: Locale(identifier: "en_US")) == "On your Mac, click Install CodexBar in NisabBridge.")
    }

    @Test func unrelatedHeartbeatErrorDoesNotHideSnapshot() throws {
        let value = PhoneSetup(heartbeat: heartbeat(lastError: "Upload failed"), snapshot: try snapshot())
        #expect(value.codexBarReady)
        #expect(value.firstReading)
        #expect(value.hint == .none)
    }

    @Test func mixedProvidersNeedOnlyOneHealthyReading() throws {
        let json = #"[{"provider":"codex","error":{"message":"Signed out"}},{"provider":"claude","usage":{"primary":{"usedPercent":10}}}]"#
        let value = PhoneSetup(heartbeat: nil, snapshot: try snapshot(json: json))
        #expect(value.firstReading)
        #expect(value.hint == .none)
    }

    @Test func emptySnapshotIsNotAFirstReading() throws {
        let value = PhoneSetup(heartbeat: nil, snapshot: try snapshot(json: "[]"))
        #expect(value.macFound)
        #expect(value.codexBarReady)
        #expect(!value.firstReading)
        #expect(value.hint.text(locale: Locale(identifier: "en_US")) == "Almost there. Waiting for the first reading.")
    }

    @Test func missingMessageRemainsExact() {
        #expect(HelperError.codexBarMissing.wireText == "CodexBar is not installed on this Mac")
    }
}
