import Foundation
import Testing
@testable import NisabCore

@Suite struct ResetCreditCalendarEventTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let locale = Locale(identifier: "en_US")
    private let timeZone = TimeZone.gmt

    private func line(remaining: TimeInterval? = 3 * 86400, available: Int = 2) -> CreditsCardLine {
        CreditsCardLine(
            label: CreditsCard.resetCreditsLabel, value: "Private account", secondary: "Private plan",
            resetCredits: ResetCredits(available: available, nextExpiresAt: remaining.map { now.addingTimeInterval($0) })
        )
    }

    private func event(_ line: CreditsCardLine, at date: Date? = nil) -> ResetCreditCalendarEvent? {
        ResetCreditCalendarEvent(line: line, providerName: "Codex", now: date ?? now, locale: locale, timeZone: timeZone)
    }

    @Test func eventContents() throws {
        let reminder = try #require(event(line()))
        let expiry = now.addingTimeInterval(3 * 86400)
        #expect(reminder.title == "Codex reset credit expires")
        #expect(reminder.startDate == expiry.addingTimeInterval(-86400))
        #expect(reminder.endDate == reminder.startDate.addingTimeInterval(900))
        #expect(reminder.alertOffset == 0)
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateStyle = .full
        formatter.timeStyle = .short
        #expect(reminder.notes == "Reset credit expires on \(formatter.string(from: expiry)).")
        #expect(!reminder.notes.contains("Private"))
        #expect(!reminder.title.contains("Private"))
    }

    @Test(arguments: [86401.0, 86400, 86399, 3601])
    func leadTime(remaining: TimeInterval) throws {
        let reminder = try #require(event(line(remaining: remaining)))
        let lead: TimeInterval = remaining > 86400 ? 86400 : 3600
        #expect(reminder.startDate == now.addingTimeInterval(remaining - lead))
        #expect(reminder.startDate > now)
    }

    @Test(arguments: [3600.0, 3599, 0, -1])
    func tooLate(remaining: TimeInterval) {
        #expect(event(line(remaining: remaining)) == nil)
    }

    @Test func missingExpiryOrNoCredits() {
        #expect(event(line(remaining: nil)) == nil)
        #expect(event(line(available: 0)) == nil)
        #expect(event(line(available: -1)) == nil)
    }

    @Test func tapTimeRecomputesEvent() throws {
        let credit = line(remaining: 86401)
        let later = now.addingTimeInterval(2)
        #expect(try #require(event(credit, at: later)).startDate == now.addingTimeInterval(86401 - 3600))
        #expect(event(credit, at: now.addingTimeInterval(86401 - 3600)) == nil)
    }

    @Test func localizedExpiry() throws {
        let french = Locale(identifier: "fr_FR")
        let zone = try #require(TimeZone(identifier: "Europe/Paris"))
        let reminder = try #require(ResetCreditCalendarEvent(line: line(), providerName: "Codex", now: now, locale: french, timeZone: zone))
        let formatter = DateFormatter()
        formatter.locale = french
        formatter.timeZone = zone
        formatter.dateStyle = .full
        formatter.timeStyle = .short
        #expect(reminder.notes.contains(formatter.string(from: now.addingTimeInterval(3 * 86400))))
        #expect(reminder.notes != event(line())?.notes)
    }

    @Test func detailRowUsesStructuredExpiryOnly() throws {
        let details = [DetailSection(rows: [
            DetailRow(label: "limit reset credits", value: "2 available", secondaryValue: "Expires someday")
        ])]
        let reset = ResetCredits(available: 2, nextExpiresAt: now.addingTimeInterval(3 * 86400))
        let credits = ProviderCredits(resetCredits: reset, balance: nil, extraUsage: nil)
        let lines = CreditsCard.lines(details: details, credits: credits, now: now)
        #expect(lines.count == 1)
        #expect(event(try #require(lines.first)) != nil)
        let unstructured = CreditsCard.lines(details: details, credits: nil, now: now)
        #expect(event(try #require(unstructured.first)) == nil)
        let noDate = ProviderCredits(resetCredits: ResetCredits(available: 2), balance: nil, extraUsage: nil)
        #expect(CreditsCard.lines(details: details, credits: noDate, now: now).allSatisfy { event($0) == nil })
    }

    @Test func onlyResetLineOffersEvent() {
        let credits = ProviderCredits(
            resetCredits: ResetCredits(available: 2, nextExpiresAt: now.addingTimeInterval(3 * 86400)),
            balance: .init(remaining: 100, creditsAvailable: true),
            extraUsage: .init(used: 1, limit: 2, balance: nil, currencyCode: nil, period: CreditsCard.resetCreditsLabel)
        )
        let details = [DetailSection(rows: [DetailRow(label: "Cloud credits", value: "50")])]
        let lines = CreditsCard.lines(details: details, credits: credits, now: now)
        #expect(lines.count == 4)
        #expect(lines.map { event($0) != nil } == [false, true, false, false])
    }

    @Test func emptyCreditsHideActionOnDetailRow() {
        let details = [DetailSection(rows: [DetailRow(label: CreditsCard.resetCreditsLabel, value: "Unavailable")])]
        let credits = ProviderCredits(resetCredits: ResetCredits(available: 0, nextExpiresAt: now.addingTimeInterval(86400)), balance: nil, extraUsage: nil)
        #expect(CreditsCard.lines(details: details, credits: credits, now: now).allSatisfy { event($0) == nil })
        #expect(CreditsCard.lines(details: [], credits: credits, now: now).isEmpty)
    }
}
