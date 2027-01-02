import ActivityKit
import Foundation
import NisabCore

struct FollowAttributes: ActivityAttributes {
    typealias ContentState = FollowState

    let isSample: Bool
    let startedAt: Date

    var continuesSince: Date? { isSample ? nil : startedAt }
}

enum FollowStorage {
    static let choiceKey = "follow.choice"
}
