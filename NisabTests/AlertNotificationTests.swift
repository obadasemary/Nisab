import Foundation
import Testing
@testable import Nisab

struct AlertNotificationTests {
    private static let recordName = "alert-codex.session.session.threshold.80.2026102823"

    private static func payload(fields: [String: Any]?, recordName: String = recordName) -> [AnyHashable: Any] {
        var query: [String: Any] = [
            "dbs": 2,
            "fo": 1,
            "rid": recordName,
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
            "aps": [String: Any](),
        ]
    }

    @Test func providerComesFromRecordFields() {
        #expect(AlertNotification.provider(from: Self.payload(fields: ["provider": "claude"])) == "claude")
    }

    @Test func providerFallsBackToRecordName() {
        #expect(AlertNotification.provider(from: Self.payload(fields: nil)) == "codex")
    }

    @Test func garbageHasNoProvider() {
        #expect(AlertNotification.provider(from: ["aps": ["alert": "hello"], "foo": 1]) == nil)
        #expect(AlertNotification.provider(from: [:]) == nil)
    }

    @Test func localFallbackOpensProvider() {
        #expect(AlertNotification.provider(from: ["provider": "codex", "resetsAt": "2026-10-28T23:00:00.000Z"]) == "codex")
    }

    @Test func pushParsesResetFields() {
        let resetsAt = Date(timeIntervalSince1970: 1_793_221_200)
        let firedAt = Date(timeIntervalSince1970: 1_793_214_000)
        let expected = AlertPush(
            recordName: Self.recordName,
            provider: "codex",
            kind: .sessionThreshold,
            windowResetsAt: resetsAt,
            threshold: 80,
            firedAt: firedAt
        )
        let dates = Self.payload(fields: [
            "provider": "codex",
            "kind": "session.threshold",
            "windowResetsAt": resetsAt,
            "threshold": 80,
            "firedAt": firedAt,
        ])
        let numbers = Self.payload(fields: [
            "provider": "codex",
            "kind": "session.threshold",
            "windowResetsAt": NSNumber(value: resetsAt.timeIntervalSince1970),
            "threshold": NSNumber(value: 80.0),
            "firedAt": NSNumber(value: firedAt.timeIntervalSince1970),
        ])

        #expect(AlertNotification.push(from: dates) == expected)
        #expect(AlertNotification.push(from: numbers) == expected)
    }

    @Test func prunedPushKeepsRecordName() {
        let push = AlertNotification.push(from: Self.payload(fields: nil))

        #expect(push == AlertPush(recordName: Self.recordName, provider: "codex", kind: .sessionThreshold, windowResetsAt: nil, threshold: 80, firedAt: nil))
    }

    @Test func kindAndThresholdComeFromRecordName() {
        let threshold = AlertNotification.push(from: Self.payload(
            fields: ["provider": "claude"],
            recordName: "alert-claude.session.session.threshold.80.2026112418"
        ))
        #expect(threshold?.kind == .sessionThreshold)
        #expect(threshold?.threshold == 80)

        let reset = AlertNotification.push(from: Self.payload(
            fields: ["provider": "claude"],
            recordName: "alert-claude.session.session.reset.2026112418"
        ))
        #expect(reset?.kind == .sessionReset)
        #expect(reset?.threshold == nil)

        let unknown = AlertNotification.push(from: Self.payload(fields: ["provider": "claude"], recordName: "alert-first"))
        #expect(unknown?.kind == nil)
        #expect(unknown?.threshold == nil)
    }

    @Test func recordFieldsWinOverRecordName() {
        let push = AlertNotification.push(from: Self.payload(fields: ["provider": "codex", "kind": "session.threshold", "threshold": 100]))

        #expect(push?.kind == .sessionThreshold)
        #expect(push?.threshold == 100)
    }

    @Test func millisecondNumbersBecomeSeconds() {
        let resetsAt = Date(timeIntervalSince1970: 1_793_221_200)
        let firedAt = Date(timeIntervalSince1970: 1_793_214_000)
        let push = AlertNotification.push(from: Self.payload(fields: [
            "provider": "codex",
            "windowResetsAt": NSNumber(value: resetsAt.timeIntervalSince1970 * 1000),
            "firedAt": NSNumber(value: firedAt.timeIntervalSince1970 * 1000),
        ]))

        #expect(push?.windowResetsAt == resetsAt)
        #expect(push?.firedAt == firedAt)
    }

    @Test func garbageHasNoPush() {
        #expect(AlertNotification.push(from: ["provider": "codex"]) == nil)
        #expect(AlertNotification.push(from: [:]) == nil)
    }
}
