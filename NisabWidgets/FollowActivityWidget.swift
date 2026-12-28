import ActivityKit
import NisabCore
import SwiftUI
import WidgetKit

struct FollowActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FollowAttributes.self) { context in
            FollowLockScreenView(state: context.state, isStale: context.isStale, isSample: context.attributes.isSample)
                .widgetURL(context.firstProviderLink)
                .displayEnvironment()
        } dynamicIsland: { context in
            let isShort = FollowLockScreenView.isShort(providers: context.state.rows.count)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    if isShort {
                        FollowReadingTime(state: context.state, isStale: context.isStale)
                            .padding(.leading, 6)
                            .displayEnvironment()
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if isShort {
                        FollowStopButton(isSample: context.attributes.isSample, isBesideSensor: true)
                            .padding(.trailing, 6)
                            .displayEnvironment()
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    FollowLockScreenView(state: context.state, isStale: context.isStale, isSample: context.attributes.isSample, place: .expanded)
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
            FollowCompactView(state: context.state, isStale: context.isStale, side: side, isNarrow: isNarrow)
                .modifier(FollowCompactMargin(side: side, isNarrow: isNarrow))
        }
        .displayEnvironment()
    }
}

private extension ActivityViewContext<FollowAttributes> {
    var firstProviderLink: URL? {
        WidgetLink.url(provider: state.rows.first?.provider, isSample: attributes.isSample)
    }
}
