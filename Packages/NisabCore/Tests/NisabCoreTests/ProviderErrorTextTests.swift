import NisabCore
import Testing

struct ProviderErrorTextTests {
    @Test(arguments: ["No Grok Build SESSION found", "Log In again", "Please SIGN IN", "Not Logged In", "COOKIE expired"])
    func signInErrors(_ error: String) {
        #expect(ProviderErrorText.message(providerTitle: "Cursor", rawError: error) == "Sign in to Cursor on your Mac")
    }

    @Test(arguments: ["KEYCHAIN is locked", "Grant Full Disk Access", "Permission denied", "Operation Not Permitted"])
    func accessErrors(_ error: String) {
        #expect(ProviderErrorText.message(providerTitle: "Codex", rawError: error) == "Allow access for Codex on your Mac")
    }

    @Test(arguments: ["Request Timeout", "Connection TIMED OUT"])
    func timeoutErrors(_ error: String) {
        #expect(ProviderErrorText.message(providerTitle: "Claude", rawError: error) == "Claude took too long to answer")
    }

    @Test func unknownErrors() {
        #expect(ProviderErrorText.message(providerTitle: "Claude", rawError: "Unexpected response") == "Couldn't read Claude on your Mac")
    }
}
