import Foundation
import Testing
@testable import NisabCore

struct WindowLabelTests {
    @Test(arguments: ["Session", "Weekly", "Total", "Fable only"])
    func knownWindowsAndOthers(_ label: String) {
        #expect(WindowLabel.text(label, locale: Locale(identifier: "en_US")) == label)
    }
}
