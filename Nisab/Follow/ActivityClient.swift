import ActivityKit
import Foundation
import NisabCore

struct RunningFollow: Equatable, Sendable {
    let id: String
    let isSample: Bool
    let startedAt: Date
    let state: FollowState
    let hasEnded: Bool
}

protocol ActivityClient: Sendable {
    var isAllowed: Bool { get }
    func follows() async -> [RunningFollow]
    func start(_ state: FollowState, isSample: Bool, startedAt: Date) async throws
    func update(_ id: String, to state: FollowState) async
    func remove(_ id: String) async
}

struct SystemActivityClient: ActivityClient {
    private static let relevance = 50.0

    var isAllowed: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    func follows() async -> [RunningFollow] {
        Activity<FollowAttributes>.activities.map { activity in
            RunningFollow(
                id: activity.id, isSample: activity.attributes.isSample, startedAt: activity.attributes.startedAt, state: activity.content.state,
                hasEnded: activity.activityState == .ended || activity.activityState == .dismissed
            )
        }
    }

    func start(_ state: FollowState, isSample: Bool, startedAt: Date) async throws {
        _ = try Activity.request(attributes: FollowAttributes(isSample: isSample, startedAt: startedAt), content: Self.content(state))
    }

    func update(_ id: String, to state: FollowState) async {
        await Self.activity(id)?.update(Self.content(state))
    }

    func remove(_ id: String) async {
        await Self.activity(id)?.end(nil, dismissalPolicy: .immediate)
    }

    private static func activity(_ id: String) -> Activity<FollowAttributes>? {
        Activity<FollowAttributes>.activities.first { $0.id == id }
    }

    private static func content(_ state: FollowState) -> ActivityContent<FollowState> {
        ActivityContent(state: state, staleDate: state.changesAt, relevanceScore: relevance)
    }
}
