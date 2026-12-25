import Foundation
import Testing
@testable import NisabCore

struct HelperErrorTests {
    private static let english = Locale(identifier: "en_US")

    @Test(arguments: [
        (HelperError.codexBarMissing, "CodexBar is not installed on this Mac"),
        (.noProviders, "CodexBar returned no providers"),
        (.timedOut, "timedOut"),
    ])
    func knownErrorsRoundTrip(_ error: HelperError, _ text: String) {
        #expect(error.wireText == text)
        #expect(HelperError(wireText: text) == error)
        #expect(error.text(locale: Self.english) == text)
    }

    @Test func unknownErrorPassesThrough() {
        let error = HelperError(wireText: "exit 3: boom")
        #expect(error == .other("exit 3: boom"))
        #expect(error.wireText == "exit 3: boom")
        #expect(error.text(locale: Self.english) == "exit 3: boom")
    }

    @Test func unknownHelperErrorStaysRawInEnglish() {
        let error = HelperError.other("exit 3: boom")
        #expect(error.text(locale: Self.english) == "exit 3: boom")
        #expect(error.details(locale: Self.english) == nil)
    }

    @Test func fullTextIsTranslatedOnlyWhenKnown() {
        let arabic = Locale(identifier: "ar")
        #expect(HelperError.other("exit 3: boom").fullText(locale: arabic) == "exit 3: boom")
        #expect(HelperError.timedOut.fullText(locale: arabic) == HelperError.timedOut.text(locale: arabic))
        #expect(HelperError.timedOut.fullText(locale: Self.english) == "timedOut")
    }

    @Test func unknownHelperErrorMovesToDetails() {
        let error = HelperError.other("exit 3: boom")
        let arabic = Locale(identifier: "ar")
        #expect(error.details(locale: arabic) == "exit 3: boom")
        #expect(!error.text(locale: arabic).contains("boom"))
    }
}
