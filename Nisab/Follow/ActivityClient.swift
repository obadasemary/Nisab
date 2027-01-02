import ActivityKit
import Foundation
import NisabCore

struct RunningFollow: Equatable, Sendable {
    let id: String
    let isSample: Bool
    let startedAt: Date
    let state: FollowState
    let hasEnded: Bool
    var isDismissed = false

    var continuesSince: Date? { isSample ? nil : startedAt }
}

enum FollowEnd: String, Sendable {
    case ended, dismissed
    case notListed = "not listed"
}

struct ReturnActivity: Equatable, Sendable {
    let id: String
    let item: PlannedReturn
    let relevance: Double
    let hasSound: Bool
    var hasEnded = false
}

struct ActivityLimitReached: Error {}

enum ReturnSound: Sendable {
    case activity, notification

    static let choice = ReturnSound.notification
}

protocol ActivityClient: Sendable {
    var isAllowed: Bool { get }
    func follows() async -> [RunningFollow]
    func start(_ state: FollowState, isSample: Bool, startedAt: Date) async throws
    func update(_ id: String, to state: FollowState) async
    func remove(_ id: String) async
    func end(of id: String) async -> FollowEnd?
    func scheduledReturns() async -> [ReturnActivity]
    func scheduleReturn(_ item: PlannedReturn, relevance: Double, hasSound: Bool) async throws -> ReturnActivity
    func endReturn(_ id: String) async
    func showReturns(theme: String?) async
}

struct SystemActivityClient: ActivityClient {
    static let relevance = 50.0
    static let silence = "Silence.caf"

    var isAllowed: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    func follows() async -> [RunningFollow] {
        Activity<FollowAttributes>.activities.map { activity in
            RunningFollow(
                id: activity.id, isSample: activity.attributes.isSample, startedAt: activity.attributes.startedAt, state: activity.content.state,
                hasEnded: activity.activityState == .ended || activity.activityState == .dismissed, isDismissed: activity.activityState == .dismissed
            )
        }
    }

    func start(_ state: FollowState, isSample: Bool, startedAt: Date) async throws {
        let attributes = FollowAttributes(isSample: isSample, startedAt: startedAt)
        _ = try Activity.request(attributes: attributes, content: Self.content(state, since: attributes.continuesSince))
    }

    func update(_ id: String, to state: FollowState) async {
        guard let activity = Self.activity(id) else { return }
        await activity.update(Self.content(state, since: activity.attributes.continuesSince))
    }

    func remove(_ id: String) async {
        await Self.activity(id)?.end(nil, dismissalPolicy: .immediate)
    }

    func end(of id: String) async -> FollowEnd? {
        guard let activity = Self.activity(id) else { return .notListed }
        for await state in activity.activityStateUpdates {
            switch state {
            case .ended: return .ended
            case .dismissed: return .dismissed
            default: continue
            }
        }
        return nil
    }

    func scheduledReturns() async -> [ReturnActivity] {
        Activity<ReturnAttributes>.activities.map(ReturnActivity.init)
    }

    func scheduleReturn(_ item: PlannedReturn, relevance: Double, hasSound: Bool) async throws -> ReturnActivity {
        do {
            return ReturnActivity(try Self.request(item, relevance: relevance, hasSound: hasSound))
        } catch ActivityAuthorizationError.targetMaximumExceeded, ActivityAuthorizationError.globalMaximumExceeded {
            throw ActivityLimitReached()
        }
    }

    private static func request(_ item: PlannedReturn, relevance: Double, hasSound: Bool) throws -> Activity<ReturnAttributes> {
        let text = ReturnRequest(item)
        return try Activity.request(
            attributes: ReturnAttributes(provider: item.provider, resetsAt: item.resetsAt, hasSound: hasSound),
            content: ActivityContent(
                state: ReturnAttributes.ContentState(isLate: false, theme: SavedTheme.load().savedName), staleDate: item.resetsAt.addingTimeInterval(ReturnAttributes.lateAfter),
                relevanceScore: relevance
            ),
            style: .standard,
            alertConfiguration: AlertConfiguration(
                title: LocalizedStringResource(stringLiteral: text.title), body: LocalizedStringResource(stringLiteral: text.body),
                sound: hasSound ? .default : .named(silence)
            ),
            start: item.resetsAt
        )
    }

    func endReturn(_ id: String) async {
        await ReturnAttributes.end { $0 == id }
    }

    func showReturns(theme: String?) async {
        for activity in Activity<ReturnAttributes>.activities where activity.content.state.theme != theme {
            let content = activity.content
            await activity.update(ActivityContent(
                state: ReturnAttributes.ContentState(isLate: content.state.isLate, theme: theme), staleDate: content.staleDate,
                relevanceScore: content.relevanceScore
            ))
        }
    }

    private static func activity(_ id: String) -> Activity<FollowAttributes>? {
        Activity<FollowAttributes>.activities.first { $0.id == id }
    }

    private static func content(_ state: FollowState, since start: Date?) -> ActivityContent<FollowState> {
        ActivityContent(state: state, staleDate: state.staleDate(since: start), relevanceScore: relevance)
    }
}

private extension ReturnActivity {
    init(_ activity: Activity<ReturnAttributes>) {
        self.init(
            id: activity.id, item: activity.attributes.item, relevance: activity.content.relevanceScore, hasSound: activity.attributes.hasSound,
            hasEnded: activity.activityState == .ended || activity.activityState == .dismissed
        )
    }
}
