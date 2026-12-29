import ActivityKit
import NisabCore
import SwiftUI
import WidgetKit

struct ReturnActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ReturnAttributes.self) { context in
            ReturnLockScreenView(item: context.attributes.item, isLate: context.isLate)
                .widgetURL(context.link)
                .displayEnvironment()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    ReturnLockScreenView(item: context.attributes.item, isLate: context.isLate, place: .expanded)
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
            .widgetURL(context.link)
        }
    }

    private func compact(_ context: ActivityViewContext<ReturnAttributes>, _ side: FollowCompactView.Side) -> some View {
        LimitedWidth { isNarrow in
            ReturnCompactView(item: context.attributes.item, isLate: context.isLate, side: side, isNarrow: isNarrow)
                .modifier(FollowCompactMargin(side: side, isNarrow: isNarrow))
        }
        .displayEnvironment()
    }
}

private extension ActivityViewContext<ReturnAttributes> {
    var isLate: Bool { isStale || state.isLate }
    var link: URL? { WidgetLink.url(provider: attributes.provider) }
}
