import SwiftUI

struct AmountText: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    static func breakingBeforeAmounts(_ text: String) -> String {
        text.replacingOccurrences(of: #"(?<=[\p{Han}\p{Hiragana}\p{Katakana}])\$"#, with: "\n\\$", options: .regularExpression)
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(text)
            Text(Self.breakingBeforeAmounts(text))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityAddTraits(.isStaticText)
    }
}
