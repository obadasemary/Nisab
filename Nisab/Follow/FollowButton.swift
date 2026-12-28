import NisabCore
import SwiftUI

struct FollowButton: View {
    let follow: FollowController
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if follow.isEnabled {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
            layout {
                Button(action: action) {
                    Label("Follow", systemImage: isFollowing ? "checkmark.circle.fill" : "dot.radiowaves.left.and.right")
                }
                .buttonStyle(.bordered)
                .accessibilityValue(isFollowing ? Text("On") : Text(verbatim: ""))
                .accessibilityIdentifier("follow")
                if follow.status == .stoppedBySystem {
                    Text("Following stopped")
                        .foregroundStyle(.secondary)
                }
            }
            .font(.subheadline)
            .wholeText()
        }
    }

    private var isFollowing: Bool { follow.status == .following }
}
