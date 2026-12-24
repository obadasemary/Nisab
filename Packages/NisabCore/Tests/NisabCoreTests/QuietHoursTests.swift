import CloudKit
import Foundation
import Testing
@testable import NisabCore

@Suite struct QuietHoursTests {
    private func date(_ iso: String) -> Date {
        ISO8601DateFormatter().date(from: iso)!
    }

    private func quiet(start: Int, end: Int, zone: String? = "Africa/Cairo") -> AlertSettings {
        AlertSettings(
            quietHoursEnabled: true,
            quietStartMinute: start,
            quietEndMinute: end,
            quietTimeZone: zone
        )
    }

    @Test func disabledIsNeverQuiet() {
        let s = AlertSettings.defaults
        #expect(!s.isQuiet(at: date("2026-11-24T20:00:00Z")))
        #expect(!s.isQuiet(at: date("2026-11-24T03:00:00Z")))
    }

    @Test func overnightWindowWrapsMidnight() {
        let s = quiet(start: 1320, end: 420)
        #expect(s.isQuiet(at: date("2026-11-24T21:30:00Z")))
        #expect(s.isQuiet(at: date("2026-11-24T04:59:00Z")))
        #expect(!s.isQuiet(at: date("2026-11-24T05:00:00Z")))
        #expect(!s.isQuiet(at: date("2026-11-24T19:59:00Z")))
    }

    @Test func sameDayWindow() {
        let s = quiet(start: 780, end: 840)
        #expect(s.isQuiet(at: date("2026-11-24T11:00:00Z")))
        #expect(!s.isQuiet(at: date("2026-11-24T12:00:00Z")))
    }

    @Test func startEqualsEndIsNeverQuiet() {
        let s = quiet(start: 480, end: 480)
        #expect(!s.isQuiet(at: date("2026-11-24T06:00:00Z")))
        #expect(!s.isQuiet(at: date("2026-11-24T18:00:00Z")))
    }

    @Test func usesStoredZoneNotMacZone() {
        let s = quiet(start: 1320, end: 420, zone: "America/New_York")
        #expect(s.isQuiet(at: date("2026-11-25T04:00:00Z")))
    }

    @Test func dstFallBackUsesWallClock() {
        let s = quiet(start: 60, end: 120, zone: "America/New_York")
        #expect(s.isQuiet(at: date("2026-11-01T06:30:00Z")))
    }

    @Test func clampedKeepsMinutesInRange() {
        let s = quiet(start: -5, end: 5000).clamped()
        #expect(s.quietStartMinute == 0)
        #expect(s.quietEndMinute == 1439)
    }

    @Test func oldCachedJSONDecodesWithDefaults() throws {
        let json = """
        {"weeklyDeficitEnabled":false,"weeklyDeficitPoints":9,"runsOutEnabled":true,\
        "runsOutLeadHours":24,"sessionThresholds":[90],"sessionResetEnabled":true,"disabledProviders":[]}
        """
        let s = try JSONDecoder().decode(AlertSettings.self, from: Data(json.utf8))
        #expect(s.weeklyDeficitPoints == 9)
        #expect(s.sessionThresholds == [90])
        #expect(!s.quietHoursEnabled)
        #expect(s.quietStartMinute == 1320)
        #expect(s.quietEndMinute == 420)
        #expect(s.quietTimeZone == nil)
    }

    @Test func untouchedSettingsRecordHasNoQuietKeys() {
        let keys = Set(CloudRecords.record(.defaults).allKeys())
        for name in ["quietHoursEnabled", "quietStartMinute", "quietEndMinute", "quietTimeZone"] {
            #expect(!keys.contains(name))
        }
    }

    @Test func quietSettingsRoundTripThroughRecord() {
        var s = quiet(start: 1380, end: 360, zone: "Europe/Istanbul")
        s.updatedAt = Date(timeIntervalSince1970: 5_000)
        #expect(CloudRecords.alertSettings(from: CloudRecords.record(s)) == s)
    }

    @Test func turnedOffStillWritesDisabledFlag() {
        var s = quiet(start: 1320, end: 420, zone: "Africa/Cairo")
        s.quietHoursEnabled = false
        let r = CloudRecords.record(s)
        #expect(r["quietHoursEnabled"] as? Int64 == 0)
    }

    @Test func quietZoneNoteNamesDifferentStoredZone() throws {
        let paris = try #require(TimeZone(identifier: "Europe/Paris"))
        let cairo = try #require(TimeZone(identifier: "Africa/Cairo"))
        let locale = Locale(identifier: "en_US")

        let note = try #require(AlertText.quietZoneNote(storedZone: "Europe/Paris", current: cairo, locale: locale))
        #expect(note.contains(paris.localizedName(for: .generic, locale: locale) ?? "Europe/Paris"))
        #expect(AlertText.quietZoneNote(storedZone: "Europe/Paris", current: paris, locale: locale) == nil)
        #expect(AlertText.quietZoneNote(storedZone: nil, current: cairo, locale: locale) == nil)
        #expect(AlertText.quietZoneNote(storedZone: "Not/AZone", current: cairo, locale: locale) == nil)
    }
}
