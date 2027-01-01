import NisabCore
import SwiftUI

struct FollowPreview {
    private struct Sample {
        let used: Double
        let week: Double
        let resetsIn: TimeInterval
        let days: Double
    }

    static let width: CGFloat = 371
    static let corner: CGFloat = 48
    private static let regionCorner: CGFloat = 28
    private static let known = ["claude", "codex", "cursor", "gemini", "antigravity"]
    private static let samples = [
        Sample(used: 62, week: 41, resetsIn: 6_062, days: 3),
        Sample(used: 35, week: 72, resetsIn: 11_560, days: 5),
        Sample(used: 18, week: 54, resetsIn: 9_340, days: 6),
        Sample(used: 44, week: 27, resetsIn: 7_518, days: 4),
        Sample(used: 71, week: 88, resetsIn: 2_889, days: 2)
    ]

    let state: FollowState
    var isStale = false

    static func providers(for choice: FollowChoice) -> [String] {
        FollowChoice(choice.providers + known).providers
    }

    static func state(_ choice: FollowChoice, count: Int, isOld: Bool = false, settings: FollowSettings, now: Date) -> FollowState {
        let rows = zip(providers(for: choice), samples).prefix(count).map { provider, sample in
            FollowRow(
                provider: provider, usedPercent: sample.used, resetsAt: now.addingTimeInterval(sample.resetsIn),
                isSession: true, observedAt: now.addingTimeInterval(isOld ? -Freshness.staleAfter - 60 : 0), windowMinutes: 300,
                week: .init(usedPercent: sample.week, resetsAt: now.addingTimeInterval(sample.days * 86_400 + 3_600), windowMinutes: 10_080)
            )
        }
        return FollowState(rows: rows, preparedAt: now, oldReadingShows: count == 1 ? settings.oldReadingShows : .resetTimer, look: settings.look)
    }
}

extension FollowPreview {
    @MainActor var lockScreen: some View {
        FollowLockScreenView(state: state, isStale: isStale, isSample: true)
            .frame(maxWidth: Self.width)
            .lockScreenText()
    }

    @MainActor var expanded: some View {
        let hasTopLine = FollowLockScreenView.hasTopLine(state)
        let regionCorner = hasTopLine ? Self.regionCorner : 0
        return VStack(spacing: 0) {
            HStack {
                if hasTopLine {
                    FollowReadingTime(state: state, isStale: isStale).padding(.leading, 6)
                    Spacer(minLength: 0)
                    FollowStopButton(isSample: true, isBesideSensor: true).padding(.trailing, 6)
                }
            }
            .frame(height: hasTopLine ? 46.33 : 36.67)
            FollowLockScreenView(state: state, isStale: isStale, isSample: true, place: .expanded)
                .clipShape(.rect(bottomLeadingRadius: regionCorner, bottomTrailingRadius: regionCorner))
        }
        .padding(.horizontal, 16.5)
        .padding(.bottom, 13)
        .frame(maxWidth: Self.width)
        .background(.black, in: .rect(cornerRadius: Self.corner))
        .islandText()
        .environment(\.colorScheme, .dark)
    }

    @MainActor func island(isNarrow: Bool = false) -> some View {
        FollowIslandSides(
            spacing: isNarrow ? 40 : 124, width: isNarrow ? 28 : 52.33,
            leading: FollowCompactView(state: state, isStale: isStale, side: .leading, isNarrow: isNarrow),
            trailing: FollowCompactView(state: state, isStale: isStale, side: .trailing, isNarrow: isNarrow)
        )
        .padding(.horizontal, 7)
        .frame(height: 36.67)
        .background(.black, in: .capsule)
        .islandText()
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
