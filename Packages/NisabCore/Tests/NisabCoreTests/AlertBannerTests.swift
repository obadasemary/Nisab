import Foundation
import Testing
import UserNotifications
@testable import NisabCore

private let arabic = DisplayLocale.make(language: "ar", base: Locale(identifier: "ar_EG"))
private let recordName = "alert-codex.weekly.weekly.deficit.2026110310"
private let englishTitle = "Codex weekly"
private let englishBody = "7% ahead of pace — runs out in 2d 3h"
private let arabicTitle = "حد Codex الأسبوعي"
private let arabicBody = "استخدامك أسرع من المعدل بـ 7%، وينفد الحد بعد يومين و3 ساعات"

private extension String {
    var withoutIsolates: String {
        String(unicodeScalars.filter { !["\u{200F}", "\u{2068}", "\u{2069}"].contains($0) }.map(Character.init))
    }
}

struct AlertBannerTests {
    private static func content(
        title: String = englishTitle,
        body: String = englishBody,
        fields: [String: Any]? = ["provider": "codex"],
        titleArgs: [Any]? = [englishTitle],
        bodyArgs: [Any]? = [englishBody]
    ) -> UNMutableNotificationContent {
        var query: [String: Any] = [
            "dbs": 2,
            "fo": 1,
            "rid": recordName,
            "sid": "alert-created",
            "zid": "_defaultZone",
            "zoid": "_defaultOwner",
        ]
        if let fields { query["af"] = fields }
        var alert: [String: Any] = ["title-loc-key": AlertSubscription.titleKey, "loc-key": AlertSubscription.bodyKey]
        if let titleArgs { alert["title-loc-args"] = titleArgs }
        if let bodyArgs { alert["loc-args"] = bodyArgs }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let aps: [String: Any] = titleArgs == nil && bodyArgs == nil ? [:] : ["alert": alert]
        content.userInfo = [
            "ck": [
                "ce": 2,
                "cid": "iCloud.com.SamuraiStudios.Nisab",
                "nid": "00000000-0000-0000-0000-000000000001",
                "qry": query,
            ] as [String: Any],
            "aps": aps,
        ]
        return content
    }

    private static func expectArabic(_ original: UNNotificationContent, sourceLocation: SourceLocation = #_sourceLocation) {
        let result = AlertBanner.make(from: original, locale: arabic)
        #expect(result.outcome == .rewritten, sourceLocation: sourceLocation)
        #expect(result.content.title.withoutIsolates == arabicTitle, sourceLocation: sourceLocation)
        #expect(result.content.body.withoutIsolates == arabicBody, sourceLocation: sourceLocation)
    }

    @Test func rewritesACloudKitPush() {
        Self.expectArabic(Self.content())
    }

    @Test(arguments: TranslatedLanguage.codes, AlertWireSample.all)
    func rewritesEveryShape(_ language: String, _ sample: AlertWireSample) {
        let locale = TranslatedLanguage.locale(language)
        let message = AlertMessage(provider: "codex", windowName: "weekly", fact: sample.fact)
        let result = AlertBanner.make(from: Self.content(body: sample.body, bodyArgs: [sample.body]), locale: locale)

        #expect(result.outcome == .rewritten)
        #expect(result.content.title == message.title(locale: locale))
        #expect(result.content.body == message.body(locale: locale))
        #expect(result.content.body != sample.body)
    }

    @Test func readsTheContentWithoutArguments() {
        Self.expectArabic(Self.content(titleArgs: nil, bodyArgs: nil))
    }

    @Test func argumentsWinOverTheContent() {
        Self.expectArabic(Self.content(title: "ALERT_TITLE", body: "ALERT_BODY"))
    }

    @Test func readsBothFromTheContentWhenOneArgumentIsUnusable() {
        Self.expectArabic(Self.content(titleArgs: ["Codex session"], bodyArgs: nil))
        Self.expectArabic(Self.content(titleArgs: nil, bodyArgs: ["80% used — resetting…"]))
        Self.expectArabic(Self.content(titleArgs: ["Codex session"], bodyArgs: [7]))
    }

    @Test func providerFallsBackToTheRecordName() {
        Self.expectArabic(Self.content(fields: nil))
    }

    @Test func keepsEverythingButTheText() {
        let original = Self.content()
        original.sound = .default
        original.threadIdentifier = "codex"
        original.badge = 3
        original.categoryIdentifier = "alert"

        let result = AlertBanner.make(from: original, locale: arabic)

        #expect(result.outcome == .rewritten)
        #expect(NSDictionary(dictionary: result.content.userInfo).isEqual(to: original.userInfo))
        #expect(result.content.sound == original.sound)
        #expect(result.content.threadIdentifier == "codex")
        #expect(result.content.badge == 3)
        #expect(result.content.categoryIdentifier == "alert")
    }

    @Test func englishIsReturnedUntouched() {
        let original = Self.content()
        let result = AlertBanner.make(from: original, locale: Locale(identifier: "en_US"))

        #expect(result.outcome == .english)
        #expect(result.content === original)
    }

    @Test(arguments: [
        ("Codex weekly", "Something new"),
        ("Codex weekly", "7% ahead of pace — runs out in 2d 3"),
        ("", ""),
        ("ALERT_TITLE", "ALERT_BODY"),
    ])
    func unknownAlertsStayAsReceived(_ title: String, _ body: String) {
        let original = Self.content(title: title, body: body, titleArgs: [title], bodyArgs: [body])
        let result = AlertBanner.make(from: original, locale: arabic)

        #expect(result.outcome == .unknownText)
        #expect(result.content === original)
    }

    @Test func noProviderStaysAsReceived() {
        let original = UNMutableNotificationContent()
        original.title = englishTitle
        original.body = englishBody
        let result = AlertBanner.make(from: original, locale: arabic)

        #expect(result.outcome == .noProvider)
        #expect(result.content === original)
    }
}
