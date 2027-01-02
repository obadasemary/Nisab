import AppIntents
import NisabCore
import SwiftUI

struct FollowContinueFooter<Reading: View, ShortReading: View>: View {
    let isSample: Bool
    @ViewBuilder let reading: Reading
    @ViewBuilder let shortReading: ShortReading

    var body: some View {
        ViewThatFits(in: .horizontal) {
            line(showsTitle: true) { reading }
            line(showsTitle: true) { shortReading }
            line(showsTitle: false) { shortReading }
        }
    }

    private func line(showsTitle: Bool, @ViewBuilder label: () -> some View) -> some View {
        HStack(spacing: 8) {
            label()
            Spacer(minLength: 0)
            FollowContinueButton(showsTitle: showsTitle)
            FollowStopButton(isSample: isSample)
        }
    }
}

struct FollowContinueButton: View {
    var showsTitle = true

    var body: some View {
        Button(intent: ContinueFollowingIntent()) {
            Group {
                if showsTitle {
                    Text("Continue", tableName: "Shared", comment: "Live Activity: button that keeps following for another 8 hours. Little room")
                } else {
                    Image(systemName: "arrow.clockwise")
                }
            }
            .followCapsule()
        }
        .buttonStyle(.plain)
        .fixedSize()
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel(Text("Continue Following", tableName: "Shared", comment: "Read by VoiceOver: button in the Live Activity that keeps following for another 8 hours"))
    }
}

extension View {
    func followCapsule() -> some View {
        font(.caption.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 2)
            .background(.primary.opacity(0.14), in: .capsule)
            .contentShape(.capsule)
    }
}
