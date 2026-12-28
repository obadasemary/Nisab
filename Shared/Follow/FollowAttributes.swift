import ActivityKit
import Foundation
import NisabCore

struct FollowAttributes: ActivityAttributes {
    typealias ContentState = FollowState

    let isSample: Bool
    let startedAt: Date
}

enum FollowStorage {
    static let choiceKey = "follow.choice"
}
