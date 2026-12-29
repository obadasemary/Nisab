import Foundation
import NisabCore
import UserNotifications

struct ReturnRequest: Equatable, Sendable {
    let item: PlannedReturn
    let title: String
    let body: String
    let hasSound: Bool
}

extension ReturnRequest {
    init(_ item: PlannedReturn, hasSound: Bool = true) {
        let time = ReadingTimestamp(item.resetsAt, now: item.resetsAt).time
        self.init(
            item: item,
            title: String(
                localized: "\(ProviderCardModel.title(for: item.provider)) should be back", locale: DisplayLocale.current,
                comment: "Notification title: an AI provider, such as Claude, can probably be used again. Nothing has confirmed it yet"
            ),
            body: String(
                localized: "Its session was due to reset at \(time)", locale: DisplayLocale.current,
                comment: "Notification text under “Claude should be back”. The value is a time"
            ),
            hasSound: hasSound
        )
    }
}

protocol ReturnNotificationCenter: Sendable {
    func pendingReturns() async -> [ReturnRequest]
    func add(_ request: ReturnRequest) async throws
    func remove(identifiers: [String]) async
}

struct SystemReturnCenter: ReturnNotificationCenter {
    func pendingReturns() async -> [ReturnRequest] {
        await UNUserNotificationCenter.current().pendingNotificationRequests().compactMap(Self.request)
    }

    func add(_ request: ReturnRequest) async throws {
        try await UNUserNotificationCenter.current().add(Self.notification(for: request, now: .now))
    }

    func remove(identifiers: [String]) async {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    static func notification(for request: ReturnRequest, now: Date) -> UNNotificationRequest {
        let item = request.item
        let content = UNMutableNotificationContent()
        content.title = request.title
        content.body = request.body
        content.sound = request.hasSound ? .default : nil
        content.userInfo = ["provider": item.provider, "resetsAt": item.resetsAt.timeIntervalSinceReferenceDate]
        content.threadIdentifier = item.provider
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, item.resetsAt.timeIntervalSince(now)), repeats: false)
        return UNNotificationRequest(identifier: item.identifier, content: content, trigger: trigger)
    }

    static func request(from notification: UNNotificationRequest) -> ReturnRequest? {
        let content = notification.content
        guard notification.identifier.hasPrefix(PlannedReturn.identifierPrefix),
              let provider = content.userInfo["provider"] as? String,
              let resetsAt = content.userInfo["resetsAt"] as? Double
        else { return nil }
        let item = PlannedReturn(provider: provider, resetsAt: Date(timeIntervalSinceReferenceDate: resetsAt))
        return ReturnRequest(item: item, title: content.title, body: content.body, hasSound: content.sound != nil)
    }
}
