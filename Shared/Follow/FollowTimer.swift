import SwiftUI

struct FollowTimer: View {
    let range: ClosedRange<Date>
    var alignment = Alignment.trailing

    static func widest(_ range: ClosedRange<Date>) -> Text {
        Text(verbatim: widestText(range)).monospacedDigit()
    }

    static func widestText(_ range: ClosedRange<Date>) -> String { isLong(range) ? "00:00:00" : "0:00:00" }

    static func isLong(_ range: ClosedRange<Date>) -> Bool {
        range.upperBound.timeIntervalSince(range.lowerBound) >= 36_000
    }

    var body: some View {
        Self.widest(range)
            .lineLimit(1)
            .hidden()
            .overlay(alignment: alignment) {
                Text(timerInterval: range, countsDown: true)
                    .multilineTextAlignment(alignment == .trailing ? .trailing : .center)
                    .lineLimit(1)
            }
    }
}
