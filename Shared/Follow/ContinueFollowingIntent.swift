import AppIntents

struct ContinueFollowingIntent: LiveActivityIntent {
    static let title = LocalizedStringResource("Continue Following", table: "Shared")
    static let isDiscoverable = false
    @MainActor static var continueFollowing: (@MainActor () async -> Void)?

    @MainActor
    func perform() async throws -> some IntentResult {
        await Self.continueFollowing?()
        return .result()
    }
}
