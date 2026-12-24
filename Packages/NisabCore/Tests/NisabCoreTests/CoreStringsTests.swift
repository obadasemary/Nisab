import Foundation
import Testing
@testable import NisabCore

struct CoreStringsTests {
    @Test func catalogIsCompiled() {
        #expect(
            CoreStrings.bundle.url(forResource: "Localizable", withExtension: "xcstrings") == nil,
            "The string catalog was not compiled. Run the package tests with xcodebuild, as CONTRIBUTING.md shows."
        )
    }

    @Test(arguments: [(1, "Reset — 1 hour available"), (2, "Reset — 2 hours available")])
    func pluralComesFromTheCatalog(_ count: Int, _ expected: String) {
        let message = AlertMessage(provider: "codex", windowName: "session", fact: .resetHours(count))
        #expect(message.body(locale: Locale(identifier: "en_US")) == expected)
    }
}
