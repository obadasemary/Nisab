import Testing
@testable import NisabCore

struct BridgeStatusTests {
    @Test(arguments: [
        (BridgeStatus.starting, "Starting", "Starting"),
        (.syncing, "Syncing", "Syncing…"),
        (.published, "Published", "Up to date"),
        (.failed, "Failed", "Sync failed"),
        (.skippedBusy, "Skipped, previous cycle still running", "Skipped, previous cycle still running"),
    ])
    func statusTexts(_ status: BridgeStatus, _ text: String, _ menu: String) {
        #expect(status.text == text)
        #expect(status.menuText(lastError: nil) == menu)
    }

    @Test func menuShortensLongErrors() {
        let error = String(repeating: "a", count: 100)
        #expect(BridgeStatus.failed.menuText(lastError: error) == String(repeating: "a", count: 79) + "…")
        #expect(BridgeStatus.failed.menuText(lastError: "exit 1") == "exit 1")
        #expect(BridgeStatus.published.menuText(lastError: error) == "Up to date")
    }

    @Test(arguments: [
        (LoginItemStatus.enabled, "Enabled"),
        (.needsApproval, "Disabled in System Settings"),
        (.notRegistered, "Not registered"),
        (.notFound, "Not found"),
        (.offInDebug, "Not registered by Debug builds"),
        (.unknown, "Unknown"),
    ])
    func loginItemTexts(_ status: LoginItemStatus, _ text: String) {
        #expect(status.text == text)
    }
}
