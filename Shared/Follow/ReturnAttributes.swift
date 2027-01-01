import ActivityKit
import Foundation
import NisabCore

struct ReturnAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let isLate: Bool
        var theme: String?
    }

    static let lateAfter: TimeInterval = 900

    let provider: String
    let resetsAt: Date
    let hasSound: Bool

    var item: PlannedReturn { PlannedReturn(provider: provider, resetsAt: resetsAt) }

    static func end(where matches: (String) -> Bool = { _ in true }) async {
        for activity in Activity<Self>.activities where matches(activity.id) {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
