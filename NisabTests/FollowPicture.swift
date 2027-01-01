import NisabCore
import SwiftUI
import UIKit
@testable import Nisab

@MainActor
struct FollowPicture {
    let title: String
    let state: FollowState
    var isStale = false

    private var preview: FollowPreview { FollowPreview(state: state, isStale: isStale) }

    var lockScreen: some View {
        preview.lockScreen
            .frame(width: FollowPreview.width)
            .modifier(LockScreenBackground())
    }

    var expanded: some View { preview.expanded.frame(width: FollowPreview.width) }

    func island(isNarrow: Bool) -> some View { preview.island(isNarrow: isNarrow) }

    var minimal: some View {
        FollowCompactView(state: state, isStale: isStale, side: .minimal)
            .frame(width: 36.67, height: 36.67)
            .background(.black, in: .circle)
            .environment(\.colorScheme, .dark)
            .environment(\.themeSurface, .island)
    }
}

struct LockScreenBackground: ViewModifier {
    @Environment(\.themeStyle) private var style

    func body(content: Content) -> some View {
        content.background(
            style.hasSystemSurfaces ? Color(uiColor: .secondarySystemBackground) : style.palette.solidCard.color, in: .rect(cornerRadius: 24)
        )
    }
}
