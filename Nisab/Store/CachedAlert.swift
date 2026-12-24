import Foundation
import NisabCore
import SwiftData

@Model
final class CachedAlert {
    @Attribute(.unique) var key: String
    var firedAt: Date
    var provider: String
    var kind: String
    var threshold: Double
    var title: String
    var body: String
    var windowResetsAt: Date?

    init(_ event: AlertEvent) {
        key = event.key
        firedAt = event.firedAt
        provider = event.provider
        kind = event.kind.rawValue
        threshold = event.threshold
        title = event.title
        body = event.body
        windowResetsAt = event.windowResetsAt
    }

    func update(from event: AlertEvent) {
        firedAt = event.firedAt
        provider = event.provider
        kind = event.kind.rawValue
        threshold = event.threshold
        title = event.title
        body = event.body
        windowResetsAt = event.windowResetsAt
    }

    var event: AlertEvent? {
        guard let rule = AlertRule(rawValue: kind) else { return nil }
        return AlertEvent(
            key: key,
            firedAt: firedAt,
            provider: provider,
            kind: rule,
            threshold: threshold,
            title: title,
            body: body,
            windowResetsAt: windowResetsAt
        )
    }
}
