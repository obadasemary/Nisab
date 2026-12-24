import NisabCore
import SwiftUI
import WidgetKit

struct WidgetPaceLine: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.redactionReasons) private var redactionReasons
    let pace: PaceText

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: pace.tone.symbol)
            Text(pace.headline)
                .lineLimit(1)
        }
        .font(.caption2.weight(.medium))
        .foregroundStyle(renderingMode == .fullColor ? pace.tone.color : .primary)
        .opacity(redactionReasons.contains(.privacy) ? 0 : 1)
        .privacySensitive()
    }
}
