import NisabCore
import SwiftUI
import UIKit
@testable import Nisab

@MainActor
struct FollowPicture {
    let title: String
    let state: FollowState
    var isStale = false

    var lockScreen: some View {
        FollowLockScreenView(state: state, isStale: isStale, isSample: false)
            .frame(width: 371)
            .background(Color(uiColor: .secondarySystemBackground), in: .rect(cornerRadius: 24))
    }

    var expanded: some View {
        VStack(spacing: 0) {
            HStack {
                if FollowLockScreenView.hasTopLine(state) {
                    FollowReadingTime(state: state, isStale: isStale).padding(.leading, 6)
                    Spacer(minLength: 0)
                    FollowStopButton(isSample: false, isBesideSensor: true).padding(.trailing, 6)
                }
            }
            .frame(height: 36.67)
            FollowLockScreenView(state: state, isStale: isStale, isSample: false, place: .expanded)
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 13)
        .frame(width: 371)
        .background(.black, in: .rect(cornerRadius: 40))
        .environment(\.colorScheme, .dark)
    }

    func island(isNarrow: Bool) -> some View {
        FollowIslandSides(
            spacing: isNarrow ? 40 : 124, width: isNarrow ? 28 : 52.33,
            leading: FollowCompactView(state: state, isStale: isStale, side: .leading, isNarrow: isNarrow),
            trailing: FollowCompactView(state: state, isStale: isStale, side: .trailing, isNarrow: isNarrow)
        )
        .padding(.horizontal, 7)
        .frame(height: 36.67)
        .background(.black, in: .capsule)
        .environment(\.colorScheme, .dark)
    }

    var minimal: some View {
        FollowCompactView(state: state, isStale: isStale, side: .minimal)
            .frame(width: 36.67, height: 36.67)
            .background(.black, in: .circle)
            .environment(\.colorScheme, .dark)
    }
}

private struct FollowIslandSides: View {
    @Environment(\.layoutDirection) private var layoutDirection
    let spacing: CGFloat
    let width: CGFloat
    let leading: FollowCompactView
    let trailing: FollowCompactView

    var body: some View {
        HStack(spacing: spacing) {
            leading.environment(\.layoutDirection, layoutDirection).frame(minWidth: width, alignment: .leading)
            ZStack(alignment: .trailing) {
                Color.clear.frame(width: width, height: 1)
                trailing.environment(\.layoutDirection, layoutDirection)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}
