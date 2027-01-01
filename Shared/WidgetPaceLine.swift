import NisabCore
import SwiftUI
import WidgetKit

struct WidgetPaceLine: View {
    @Environment(\.themeStyle) private var style
    @Environment(\.redactionReasons) private var redactionReasons
    let pace: PaceText

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: pace.tone.symbol)
            Text(pace.headline)
                .lineLimit(1)
        }
        .font(.caption2.weight(.medium))
        .foregroundStyle(style.color(pace.tone))
        .opacity(redactionReasons.contains(.privacy) ? 0 : 1)
        .privacySensitive()
    }
}
