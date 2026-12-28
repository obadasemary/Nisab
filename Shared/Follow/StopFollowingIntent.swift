import ActivityKit
import AppIntents
import Foundation

struct StopFollowingIntent: LiveActivityIntent {
    static let title = LocalizedStringResource("Stop Following", table: "Shared")
    static let isDiscoverable = false
    @MainActor static var stop: (@MainActor (_ isSample: Bool) async -> Void)?

    @Parameter(title: LocalizedStringResource("Sample", table: "Shared"))
    var isSample: Bool

    init() {}

    init(isSample: Bool) {
        self.isSample = isSample
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        if let stop = Self.stop {
            await stop(isSample)
            return .result()
        }
        for activity in Activity<FollowAttributes>.activities where activity.attributes.isSample == isSample {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        Self.clearChoice(isSample: isSample, in: UserDefaults(suiteName: WidgetData.appGroup))
        return .result()
    }

    static func clearChoice(isSample: Bool, in defaults: UserDefaults?) {
        guard !isSample else { return }
        defaults?.removeObject(forKey: FollowStorage.choiceKey)
    }
}
