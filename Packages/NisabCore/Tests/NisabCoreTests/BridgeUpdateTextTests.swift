#if os(macOS)
import Foundation
import Testing
@testable import NisabCore

private struct Catalog: Decodable {
    let strings: [String: CatalogEntry]
}

private struct CatalogEntry: Decodable {
    let localizations: [String: CatalogText]?
}

private struct CatalogText: Decodable {
    let stringUnit: [String: String]?
}

@Suite struct BridgeUpdateTextTests {
    private static func sentences() throws -> [String: String] {
        let file = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../../../../NisabBridge/Localizable.xcstrings").standardized
        let key = "Version %@ needs %@ or later"
        let catalog = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: file))
        let entry = try #require(catalog.strings[key])
        return ["en": key].merging((entry.localizations ?? [:]).compactMapValues { $0.stringUnit?["value"] }) { _, translated in translated }
    }

    private static func text(_ language: String, _ sentence: String) -> String {
        BridgeUpdateText.needsNewerMacOS("26.0", locale: DisplayLocale.make(language: language, base: Locale(identifier: language))) { system in
            String(format: sentence, "0.2", system)
        }
    }

    @Test func englishNamesMacOSOnce() throws {
        let sentence = try #require(try Self.sentences()["en"])
        #expect(Self.text("en", sentence) == "Version 0.2 needs macOS 26.0 or later")
    }

    @Test func aSentenceWithoutMacOSKeepsTheName() {
        #expect(Self.text("en", "Version %1$@ needs %2$@ or later") == "Version 0.2 needs macOS 26.0 or later")
    }

    @Test func otherLanguagesReadAsBefore() throws {
        let sentences = try Self.sentences()
        #expect(Self.text("ar", try #require(sentences["ar"])) == "يتطلب الإصدار 0.2 نظام \u{2068}macOS 26.0\u{2069} أو أحدث")
        #expect(Self.text("es", try #require(sentences["es"])) == "La versión 0.2 requiere macOS 26.0 o posterior")
    }

    @Test func everyLanguageNamesMacOSOnce() throws {
        for (language, sentence) in try Self.sentences() {
            #expect(Self.text(language, sentence).components(separatedBy: "macOS").count == 2, "\(language)")
        }
    }
}
#endif
