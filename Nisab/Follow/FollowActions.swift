import SwiftUI

struct FollowActions: View {
    @Environment(\.themeStyle) private var style
    let isFollowing: Bool
    let isStarting: Bool
    let canSubmit: Bool
    let hasFailed: Bool
    let start: () -> Void
    let stop: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            if hasFailed {
                Text("Could not start following. Check your internet connection, then try again.")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("followFailure")
            }
            if isFollowing {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        stopButton.fixedSize()
                        startButton
                    }
                    VStack(spacing: 12) {
                        startButton
                        stopButton
                    }
                }
            } else {
                startButton
            }
        }
        .controlSize(.large)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var startButton: some View {
        Button(action: start) {
            Text(isFollowing ? "Update" : "Start Following")
                .foregroundStyle(style.textOnTint)
                .opacity(isStarting ? 0 : 1)
                .frame(maxWidth: .infinity)
                .overlay {
                    if isStarting { ProgressView().accessibilityHidden(true) }
                }
        }
        .buttonStyle(.glassProminent)
        .disabled(isStarting || !canSubmit)
        .accessibilityIdentifier("startFollowing")
    }

    private var stopButton: some View {
        Button(role: .destructive, action: stop) {
            Text("Stop Following", tableName: "Shared")
                .foregroundStyle(style.critical)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
        .accessibilityIdentifier("stopFollowing")
    }
}
