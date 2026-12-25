#if os(macOS)
import CloudKit
import Foundation
import Testing
@testable import NisabCore

private let arabic = DisplayLocale.make(language: "ar", base: Locale(identifier: "ar_SA"))
private let english = Locale(identifier: "en_US")

struct ErrorTextTests {
    private static let offline = NSError(
        domain: NSURLErrorDomain, code: -1009, userInfo: [NSLocalizedDescriptionKey: "يبدو أن اتصال الإنترنت مقطوع."]
    )

    @Test func systemErrorsLoseTheirTranslationOnAnArabicMac() {
        let cloud = CKError(_nsError: NSError(domain: CKErrorDomain, code: 3, userInfo: [
            NSLocalizedDescriptionKey: "الشبكة غير متاحة", NSUnderlyingErrorKey: Self.offline,
        ]))
        #expect(ErrorText.describe(Self.offline, locale: arabic) == "Error Domain=NSURLErrorDomain Code=-1009")
        #expect(ErrorText.describe(cloud, locale: arabic) == "Error Domain=CKErrorDomain Code=3 (Error Domain=NSURLErrorDomain Code=-1009)")
        #expect(ErrorText.describe(CocoaError(.fileNoSuchFile), locale: arabic) == "Error Domain=NSCocoaErrorDomain Code=4")
    }

    @Test func ourOwnErrorsKeepTheirText() {
        #expect(ErrorText.describe(FakeStoreError(description: "rejected"), locale: arabic) == "rejected")
        #expect(ErrorText.describe(CloudRecordError.schemaVersion(2), locale: arabic) == "schemaVersion(2)")
    }

    @Test func englishMacsKeepTheFullDescription() {
        let error: any Error = CocoaError(.fileNoSuchFile)
        #expect(ErrorText.describe(error, locale: english) == String(describing: error))
    }
}
#endif
