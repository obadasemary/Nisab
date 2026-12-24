import CloudKit
import Foundation
import Testing
@testable import NisabCore

struct AlertSubscriptionTests {
    @Test func subscriptionMatchesRuling() {
        let subscription = AlertSubscription.make()
        #expect(subscription.subscriptionID == "alert-created")
        #expect(subscription.recordType == "Alert")
        #expect(subscription.querySubscriptionOptions == [.firesOnRecordCreation])
        let info = subscription.notificationInfo
        #expect(info?.titleLocalizationKey == "ALERT_TITLE")
        #expect(info?.titleLocalizationArgs == ["title"])
        #expect(info?.alertLocalizationKey == "ALERT_BODY")
        #expect(info?.alertLocalizationArgs == ["body"])
        #expect(info?.soundName == "default")
        #expect(info?.shouldSendContentAvailable == true)
        #expect(info?.shouldSendMutableContent == true)
        #expect(info?.desiredKeys == ["provider", "windowResetsAt", "firedAt"])
    }

    @Test func providerFromRecordName() {
        #expect(AlertSubscription.provider(fromRecordName: "alert-claude.weekly.weekly.deficit.2026110310") == "claude")
        #expect(AlertSubscription.provider(fromRecordName: "state-claude.x") == nil)
        #expect(AlertSubscription.provider(fromRecordName: "snapshot-latest") == nil)
    }

    private static func push(fields: [String: Any]?) -> [AnyHashable: Any] {
        var query: [String: Any] = [
            "dbs": 2,
            "fo": 1,
            "rid": "alert-codex.weekly.weekly.deficit.2026110310",
            "sid": "alert-created",
            "zid": "_defaultZone",
            "zoid": "_defaultOwner",
        ]
        if let fields { query["af"] = fields }
        return [
            "ck": [
                "ce": 2,
                "cid": "iCloud.com.SamuraiStudios.Nisab",
                "nid": "00000000-0000-0000-0000-000000000001",
                "qry": query,
            ] as [String: Any],
        ]
    }

    @Test func providerFromUserInfo() {
        #expect(AlertSubscription.provider(fromUserInfo: Self.push(fields: ["provider": "claude"])) == "claude")
        #expect(AlertSubscription.provider(fromUserInfo: Self.push(fields: nil)) == "codex")
        #expect(AlertSubscription.provider(fromUserInfo: ["provider": "codex"]) == "codex")
        #expect(AlertSubscription.provider(fromUserInfo: ["provider": ""]) == nil)
        #expect(AlertSubscription.provider(fromUserInfo: ["aps": ["alert": "hello"]]) == nil)
        #expect(AlertSubscription.provider(fromUserInfo: [:]) == nil)
    }
}
