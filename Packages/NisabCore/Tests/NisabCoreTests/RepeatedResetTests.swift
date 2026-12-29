import Foundation
import Testing
import UserNotifications
@testable import NisabCore

struct RepeatedResetTests {
    private static let reset = FollowFixture.now + 3_600
    private static let late = reset + 120

    private static func announced(_ state: AnnouncedReturns.State = .pending) -> AnnouncedReturns {
        var returns = AnnouncedReturns()
        let item = PlannedReturn(provider: "claude", resetsAt: reset)
        returns.accept(item, observedAt: FollowFixture.now)
        if state == .cancelled { returns.cancel(item, now: FollowFixture.now) }
        return returns
    }

    private static func alert(
        _ resetsAt: Date = reset, provider: String = "claude", rule: AlertRule = .sessionReset, field: Any? = nil, hasFields: Bool = true
    ) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "Claude session"
        content.body = "Reset — 5 hours available"
        content.sound = .default
        content.threadIdentifier = "claude"
        let threshold = rule == .sessionThreshold ? 80 : nil
        let key = AlertKey.make(provider: provider, window: "session", rule: rule, threshold: threshold, resetsAt: resetsAt)
        var query: [String: Any] = [
            "dbs": 2, "fo": 1, "rid": CloudRecords.Alert.prefix + key, "sid": "alert-created", "zid": "_defaultZone", "zoid": "_defaultOwner",
        ]
        if hasFields { query["af"] = ["provider": provider, "windowResetsAt": field ?? resetsAt.timeIntervalSince1970 * 1_000] as [String: Any] }
        content.userInfo = [
            "ck": ["ce": 2, "cid": "iCloud.com.SamuraiStudios.Nisab", "nid": "00000000-0000-0000-0000-000000000001", "qry": query] as [String: Any],
            "aps": [String: Any](),
        ]
        return content
    }

    private static func expectUnchanged(
        _ content: UNNotificationContent, announced: AnnouncedReturns = announced(), now: Date = late, sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let result = RepeatedReset.quiet(content, announced: announced, now: now)
        #expect(result === content, sourceLocation: sourceLocation)
        #expect(result.sound == .default, sourceLocation: sourceLocation)
        #expect(result.interruptionLevel == .active, sourceLocation: sourceLocation)
    }

    @Test(arguments: [true, false])
    func repeatedResetIsSilentAndPassive(_ hasFields: Bool) {
        let original = Self.alert(hasFields: hasFields)
        let result = RepeatedReset.quiet(original, announced: Self.announced(), now: Self.late)
        #expect(result.sound == nil)
        #expect(result.interruptionLevel == .passive)
        #expect(result.title == original.title)
        #expect(result.body == original.body)
        #expect(result.threadIdentifier == "claude")
        #expect(NSDictionary(dictionary: result.userInfo).isEqual(to: original.userInfo))
    }

    @Test func englishIsQuietToo() {
        let banner = AlertBanner.make(from: Self.alert(), locale: Locale(identifier: "en_US"))
        #expect(banner.outcome == .english)
        #expect(RepeatedReset.quiet(banner.content, announced: Self.announced(), now: Self.late).sound == nil)
    }

    @Test(arguments: TranslatedLanguage.codes)
    func aTranslatedAlertIsQuietAndTranslated(_ language: String) {
        let banner = AlertBanner.make(from: Self.alert(), locale: TranslatedLanguage.locale(language))
        #expect(banner.outcome == .rewritten)
        let result = RepeatedReset.quiet(banner.content, announced: Self.announced(), now: Self.late)
        #expect(result.sound == nil)
        #expect(result.body == banner.content.body)
    }

    @Test func otherResetKeepsItsSound() {
        Self.expectUnchanged(Self.alert(provider: "codex"))
        Self.expectUnchanged(Self.alert(rule: .sessionThreshold))
        Self.expectUnchanged(UNMutableNotificationContent.local())
    }

    @Test func laterSessionKeepsItsSound() {
        Self.expectUnchanged(Self.alert(Self.reset + 18_000))
        Self.expectUnchanged(Self.alert(), now: Self.reset + 1_800)
    }

    @Test func aResetThatMovedKeepsItsSound() {
        Self.expectUnchanged(Self.alert(Self.reset + 1_200), now: Self.reset + 1_260)
        #expect(RepeatedReset.quiet(Self.alert(Self.reset + 5), announced: Self.announced(), now: Self.late).sound == nil)
    }

    @Test func anAlertBeforeTheReturnKeepsItsSound() {
        Self.expectUnchanged(Self.alert(), now: Self.reset - 1)
    }

    @Test func withoutAnAnnouncedReturnTheAlertKeepsItsSound() {
        Self.expectUnchanged(Self.alert(), announced: AnnouncedReturns())
        Self.expectUnchanged(Self.alert(), announced: Self.announced(.cancelled))
        Self.expectUnchanged(Self.alert(), announced: AnnouncedReturns.load(from: nil))
    }

    @Test func pushDatesAreReadInSecondsAndMilliseconds() {
        #expect(PushDate.parse(Self.reset) == Self.reset)
        #expect(PushDate.parse(Self.reset.timeIntervalSince1970) == Self.reset)
        #expect(PushDate.parse(Self.reset.timeIntervalSince1970 * 1_000) == Self.reset)
        #expect(PushDate.parse("x") == nil)
        #expect(PushDate.parse(nil) == nil)
    }
}

private extension UNMutableNotificationContent {
    static func local() -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.sound = .default
        content.userInfo = ["provider": "claude"]
        return content
    }
}
