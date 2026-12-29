import ActivityKit
import AppIntents
import Foundation
import NisabCore
import UserNotifications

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
        if !isSample { await ReturnAttributes.end() }
        let defaults = UserDefaults(suiteName: WidgetData.appGroup)
        Self.clearChoice(isSample: isSample, in: defaults)
        let returns = Self.cancelReturns(isSample: isSample, in: defaults, now: .now)
        if !returns.isEmpty { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: returns) }
        return .result()
    }

    static func cancelReturns(isSample: Bool, in defaults: UserDefaults?, now: Date) -> [String] {
        guard !isSample else { return [] }
        var returns = AnnouncedReturns.load(from: defaults)
        let identifiers = returns.cancelAll(now: now)
        returns.save(to: defaults)
        return identifiers
    }

    static func clearChoice(isSample: Bool, in defaults: UserDefaults?) {
        guard !isSample else { return }
        defaults?.removeObject(forKey: FollowStorage.choiceKey)
    }
}
