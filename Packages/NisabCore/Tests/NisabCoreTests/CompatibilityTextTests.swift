import Foundation
import Testing
@testable import NisabCore

@Suite struct CompatibilityTextTests {
    private let now = Date(timeIntervalSince1970: 1_793_000_000)

    private func heartbeat(
        cliVersion: String? = "0.85.0",
        previous: String? = nil,
        updatedAt: Date? = nil,
        compatibility: CompatibilityVerdict? = nil,
        issues: [String] = []
    ) -> Heartbeat {
        Heartbeat(
            lastSeenAt: now, macName: "Studio", helperVersion: "0.1", lastError: nil,
            cliVersion: cliVersion, previousCliVersion: previous, cliUpdatedAt: updatedAt,
            compatibility: compatibility, compatibilityIssues: issues
        )
    }

    @Test func bannerHiddenWhenOk() {
        #expect(CompatibilityText.banner(heartbeat(compatibility: .ok)) == nil)
    }

    @Test func bannerHiddenWhenUnknown() {
        #expect(CompatibilityText.banner(heartbeat(compatibility: nil)) == nil)
    }

    @Test func bannerForDegraded() {
        let text = CompatibilityText.banner(heartbeat(compatibility: .degraded, issues: ["Cursor: unreadable", "Other"]))
        #expect(text == "CodexBar 0.85.0: some data isn't readable yet. Cursor: unreadable")
    }

    @Test func compatibilityBannerDropsTheEnglishLineInArabic() throws {
        let degraded = heartbeat(compatibility: .degraded, issues: ["Cursor: unreadable"])
        #expect(CompatibilityText.banner(degraded, locale: Locale(identifier: "en_US"))
            == "CodexBar 0.85.0: some data isn't readable yet. Cursor: unreadable")
        let arabic = try #require(CompatibilityText.banner(degraded, locale: Locale(identifier: "ar")))
        #expect(arabic.contains("0.85.0"))
        #expect(!arabic.contains("Cursor: unreadable"))
    }

    @Test func bannerForUnreadable() {
        #expect(CompatibilityText.banner(heartbeat(cliVersion: nil, compatibility: .unreadable))
            == "CodexBar ?: some data isn't readable yet.")
    }

    @Test func updateNoteWithinSevenDays() {
        let note = CompatibilityText.updateNote(
            heartbeat(previous: "0.84.0", updatedAt: now.addingTimeInterval(-7200)), now: now
        )
        #expect(note == "updated from 0.84.0 · 2 hours ago")
    }

    @Test func updateNoteHiddenAfterSevenDays() {
        let old = heartbeat(previous: "0.84.0", updatedAt: now.addingTimeInterval(-7 * 86_400))
        #expect(CompatibilityText.updateNote(old, now: now) == nil)
        #expect(CompatibilityText.updateNote(heartbeat(previous: "0.84.0"), now: now) == nil)
    }

    @Test func statusTexts() {
        #expect(CompatibilityText.status(heartbeat(compatibility: .ok)) == "OK")
        #expect(CompatibilityText.status(heartbeat(compatibility: .degraded, issues: ["A", "B"])) == "A\nB")
        #expect(CompatibilityText.status(heartbeat(compatibility: nil)) == "Unknown")
        #expect(CompatibilityText.versionValue(heartbeat(cliVersion: nil)) == "Unknown")
        #expect(CompatibilityText.versionValue(heartbeat()) == "0.85.0")
    }
}
