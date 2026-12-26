import NisabCore
import SwiftUI

struct PaceLabel: View {
    let pace: PaceText
    var isOld = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: pace.tone.symbol)
            Text(text)
        }
        .font(.footnote.weight(.medium))
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(isOld ? Color.secondary : pace.tone.color)
    }

    private var text: String {
        guard let detail = pace.detail else { return pace.headline }
        return DisplayText.joined([pace.headline, detail], .dot)
    }
}
