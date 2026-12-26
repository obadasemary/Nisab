import SwiftUI

struct StaleBanner: View {
    static let dimmedOpacity = 0.55

    let message: String
    var details: String?
    @Environment(\.dynamicTypeSize) private var typeSize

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
            .foregroundStyle(.orange)
            .wholeText()
            if let details {
                ProviderErrorDisclosure(details: details)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
