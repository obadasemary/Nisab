import SwiftUI

struct FollowTimer: View {
    let range: ClosedRange<Date>
    var alignment = Alignment.trailing

    private var widest: String {
        Self.isLong(range) ? "00:00:00" : "0:00:00"
    }

    static func isLong(_ range: ClosedRange<Date>) -> Bool {
        range.upperBound.timeIntervalSince(range.lowerBound) >= 36_000
    }

    var body: some View {
        Text(verbatim: widest)
            .lineLimit(1)
            .hidden()
            .overlay(alignment: alignment) {
                Text(timerInterval: range, countsDown: true)
                    .multilineTextAlignment(alignment == .trailing ? .trailing : .center)
                    .lineLimit(1)
            }
            .monospacedDigit()
    }
}
