import SwiftUI
import Testing
@testable import Nisab

@Suite @MainActor
struct WindowBarViewTests {
    @Test(arguments: ["الجلسة", "Claude + GPT Session"])
    func textWrapsInsteadOfBeingCut(_ label: String) {
        let row = WindowRow(label: label, usedPercent: 67, countdown: "يتجدد بعد ساعة و58 دقيقة")
        let host = UIHostingController(rootView: WindowBarView(row: row, fill: .state(.orange)).dynamicTypeSize(.accessibility5))
        let full = host.sizeThatFits(in: CGSize(width: 338, height: CGFloat.infinity)).height
        let squeezed = host.sizeThatFits(in: CGSize(width: 338, height: 1)).height

        #expect(squeezed == full)
    }
}
