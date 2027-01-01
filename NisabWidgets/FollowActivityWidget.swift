import ActivityKit
import NisabCore
import SwiftUI
import WidgetKit

struct FollowActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FollowAttributes.self) { context in
            FollowLockScreenView(
                state: context.state, isStale: context.isOutdated, isSample: context.attributes.isSample, offersContinue: context.offersContinue
            )
                .widgetURL(context.firstProviderLink)
                .lockScreenTheme(context.theme)
                .displayEnvironment()
        } dynamicIsland: { context in
            let hasTopLine = FollowLockScreenView.hasTopLine(context.state)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    if hasTopLine {
                        FollowReadingTime(state: context.state, isStale: context.isOutdated)
                            .padding(.leading, 6)
                            .islandTheme(context.theme)
                            .displayEnvironment()
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if hasTopLine {
                        FollowStopButton(isSample: context.attributes.isSample, isBesideSensor: true)
                            .padding(.trailing, 6)
                            .islandTheme(context.theme)
                            .displayEnvironment()
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    FollowLockScreenView(state: context.state, isStale: context.isOutdated, isSample: context.attributes.isSample, place: .expanded)
                        .islandTheme(context.theme)
                        .displayEnvironment()
                }
            } compactLeading: {
                compact(context, .leading)
            } compactTrailing: {
                compact(context, .trailing)
            } minimal: {
                compact(context, .minimal)
            }
            .contentMargins(.horizontal, 0, for: .compactLeading)
            .contentMargins(.horizontal, 0, for: .compactTrailing)
            .widgetURL(context.firstProviderLink)
        }
    }

    private func compact(_ context: ActivityViewContext<FollowAttributes>, _ side: FollowCompactView.Side) -> some View {
        LimitedWidth { isNarrow in
            FollowCompactView(state: context.state, isStale: context.isOutdated, side: side, isNarrow: isNarrow)
                .modifier(FollowCompactMargin(side: side, isNarrow: isNarrow))
        }
        .islandTheme(context.theme)
        .displayEnvironment()
    }
}

private extension ActivityViewContext<FollowAttributes> {
    var theme: Theme { Theme.saved(state.theme) }

    var isOutdated: Bool { state.isOutdated(since: attributes.continuesSince, isStale: isStale) }

    var offersContinue: Bool { state.offersContinue(since: attributes.continuesSince, isStale: isStale) }

    var firstProviderLink: URL? {
        WidgetLink.url(provider: state.rows.first?.provider, isSample: attributes.isSample)
    }
}
