import SwiftUI

struct StaleBanner: View {
    static let dimmedOpacity = 0.55

    let message: String
    var details: String?
    @Environment(\.themeStyle) private var style
    @Environment(\.dynamicTypeSize) private var typeSize

    private var radius: CGFloat { style.hasSystemSurfaces ? 14 : min(style.theme.card.radius, 14) }

    private var background: AnyShapeStyle {
        style.hasSystemSurfaces ? AnyShapeStyle(style.warning.opacity(0.15)) : AnyShapeStyle(style.palette.solidCard.color)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Group {
                if typeSize.isAccessibilitySize {
                    Image(systemName: "exclamationmark.triangle.fill").accessibilityHidden(true)
                    Text(message)
                } else {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                }
            }
            .font(.subheadline)
            .foregroundStyle(style.warning)
            .wholeText()
            if let details {
                ProviderErrorDisclosure(details: details)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(background, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}
