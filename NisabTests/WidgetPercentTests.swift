import Foundation
import NisabCore
import Testing
@testable import Nisab

struct WidgetPercentTests {
    private static let english = Locale(identifier: "en_US")
    private static let arabic = DisplayLocale.make(language: "ar", base: Locale(identifier: "ar_EG"))

    @Test func arabicIsTheNumberAndASign() {
        #expect(WidgetContent.WindowEntry.percentText(32, locale: Self.arabic) == "32%")
    }

    @Test(arguments: Array(stride(from: 0.5, through: 99.5, by: 1)) + [62.5])
    func arabicRoundsLikeEnglish(_ used: Double) {
        let english = WidgetContent.WindowEntry.percentText(used, locale: Self.english)
        #expect(WidgetContent.WindowEntry.percentText(used, locale: Self.arabic) == english)
    }
}
