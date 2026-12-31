import Foundation
import NisabCore

struct FollowSettings: Codable, Equatable, Sendable {
    enum Announce: String, Codable, CaseIterable, Sendable { case notification, liveActivity, both }

    var announce = Announce.both
    var timing = ReturnTiming.afterAlertLevel
    var oldReadingShows = OldReadingShows.resetTimer
    var look = FollowLook()

    func oldReadingShows(for choice: FollowChoice) -> OldReadingShows {
        choice.providers.count == 1 ? oldReadingShows : .resetTimer
    }

    var hasDefaultLook: Bool { self == withDefaultLook }

    var withDefaultLook: FollowSettings { FollowSettings(announce: announce, timing: timing) }

    func note(canNotify: Bool) -> String? {
        switch (announce, canNotify) {
        case (.notification, _), (.both, false):
            nil
        case (.liveActivity, false):
            String(
                localized: "The Live Activity can only be planned while Nisab is open. Otherwise you won’t be told.", locale: DisplayLocale.current,
                comment: "Under the setting for how a return is announced, while notifications are off"
            )
        case (.liveActivity, true) where timing == .afterAlertLevel:
            String(
                localized: "The Live Activity can only be planned while Nisab is open. Otherwise you get the normal reset alert.",
                locale: DisplayLocale.current, comment: "Under the setting for how a return is announced, when only the Live Activity is chosen"
            )
        case (.liveActivity, true), (.both, true):
            String(
                localized: "The Live Activity can only be planned while Nisab is open. Otherwise you get the notification.",
                locale: DisplayLocale.current, comment: "Under the setting for how a return is announced"
            )
        }
    }
}

extension FollowSettings {
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func value<Value: Decodable>(_ key: CodingKeys, or standard: Value) -> Value {
            (try? container.decode(Value.self, forKey: key)) ?? standard
        }
        announce = value(.announce, or: announce)
        timing = value(.timing, or: timing)
        oldReadingShows = value(.oldReadingShows, or: oldReadingShows)
        look = value(.look, or: look)
    }
}
