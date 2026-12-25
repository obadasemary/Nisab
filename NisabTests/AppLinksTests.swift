import Foundation
import Testing
@testable import Nisab

@Suite struct AppLinksTests {
    @Test func opensThePublicPages() {
        #expect(AppLinks.privacyPolicy.absoluteString == "https://github.com/obadasemary/Nisab/blob/main/PRIVACY.md")
        #expect(AppLinks.support.absoluteString == "https://github.com/obadasemary/Nisab/blob/main/SUPPORT.md")
    }
}
