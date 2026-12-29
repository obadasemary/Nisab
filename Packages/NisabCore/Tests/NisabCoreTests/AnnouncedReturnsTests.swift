import Foundation
import Testing
@testable import NisabCore

struct AnnouncedReturnsTests {
    private static let now = FollowFixture.now
    private static let reset = now + 3_600
    private static let item = PlannedReturn(provider: "claude", resetsAt: reset)

    private static func key(_ date: Date = reset, provider: String = "claude", window: String = "session", rule: AlertRule = .sessionReset) -> String {
        AlertKey.make(provider: provider, window: window, rule: rule, threshold: nil, resetsAt: date)
    }

    private static func announced(_ item: PlannedReturn = item) -> AnnouncedReturns {
        var returns = AnnouncedReturns()
        returns.accept(item, observedAt: now)
        return returns
    }

    @Test func aReturnRepeatsTheAlertOnlyAfterItsTime() {
        let returns = Self.announced()
        #expect(!returns.contains(provider: "claude", alertKey: Self.key(), now: Self.reset - 1))
        #expect(returns.contains(provider: "claude", alertKey: Self.key(), now: Self.reset))
        #expect(returns.contains(provider: "claude", alertKey: Self.key(), now: Self.reset + 1_799))
        #expect(!returns.contains(provider: "claude", alertKey: Self.key(), now: Self.reset + 1_800))
    }

    @Test func onlyTheSameSessionOfTheSameProviderIsARepeat() {
        let returns = Self.announced()
        let now = Self.reset + 120
        #expect(!returns.contains(provider: "codex", alertKey: Self.key(provider: "codex"), now: now))
        #expect(!returns.contains(provider: "claude", alertKey: Self.key(window: "extra-5h"), now: now))
        #expect(!returns.contains(provider: "claude", alertKey: Self.key(rule: .weeklyDeficit), now: now))
        #expect(!returns.contains(provider: "claude", alertKey: Self.key(Self.reset + 18_000), now: now))
    }

    @Test func aFewSecondsDoNotMakeAnotherReset() {
        let returns = Self.announced()
        let now = Self.reset + 120
        #expect(returns.contains(provider: "claude", alertKey: Self.key(Self.reset + 7), resetsAt: Self.reset + 7, now: now))
        #expect(returns.contains(provider: "claude", alertKey: Self.key(Self.reset - 7), resetsAt: Self.reset - 7, now: now))
        #expect(!returns.contains(provider: "claude", alertKey: Self.key(Self.reset + 1_200), resetsAt: Self.reset + 1_200, now: now))
    }

    @Test func aCancelledReturnCountsForNothing() {
        var returns = Self.announced()
        returns.cancel(Self.item, now: Self.now)
        #expect(returns.entries.map(\.state) == [.cancelled])
        #expect(!returns.contains(provider: "claude", alertKey: Self.key(), now: Self.reset + 60))
        #expect(!returns.covers(provider: "claude", resetsAt: Self.reset))
    }

    @Test func aReturnThatWasAlreadyAnnouncedCannotBeCancelled() {
        var returns = Self.announced()
        returns.cancel(Self.item, now: Self.reset)
        #expect(returns.entries.map(\.state) == [.passed])
        #expect(returns.contains(provider: "claude", alertKey: Self.key(), now: Self.reset + 60))
    }

    @Test func cancellingAllKeepsWhatWasAlreadyAnnounced() {
        var returns = Self.announced()
        returns.accept(PlannedReturn(provider: "codex", resetsAt: Self.now + 60), observedAt: Self.now)
        returns.block([PlannedReturn(provider: "gemini", resetsAt: Self.reset)])
        #expect(returns.cancelAll(now: Self.now + 90) == ["follow-return.claude"])
        #expect(returns.entries.map(\.state) == [.cancelled, .passed])
        #expect(returns.blocked.isEmpty)
        #expect(returns.covers(provider: "codex", resetsAt: Self.now + 60))
    }

    @Test func aMomentIsFiveMinutesAndASessionAnHour() {
        #expect(Self.item.isSameMoment(as: Self.reset - 300))
        #expect(!Self.item.isSameMoment(as: Self.reset + 301))
        #expect(Self.item.isSameSession(as: Self.reset + 3_599))
        #expect(!Self.item.isSameSession(as: Self.reset - 3_600))
    }

    @Test func acceptingAgainReplacesTheEarlierEntry() {
        var returns = Self.announced()
        returns.cancel(Self.item, now: Self.now)
        returns.accept(Self.item, observedAt: Self.now + 60)
        #expect(returns.entries == [.init(item: Self.item, state: .pending, observedAt: Self.now + 60)])
    }

    @Test func pendingAndPassedReturnsCoverTheReminder() {
        var returns = Self.announced()
        #expect(returns.covers(provider: "claude", resetsAt: Self.reset + 7))
        #expect(!returns.covers(provider: "claude", resetsAt: Self.reset + 1_200))
        #expect(!returns.covers(provider: "codex", resetsAt: Self.reset))
        returns.settle(now: Self.reset + 1_799)
        #expect(returns.entries.map(\.state) == [.passed])
        #expect(returns.covers(provider: "claude", resetsAt: Self.reset))
        returns.settle(now: Self.reset + 1_800)
        #expect(returns.entries.isEmpty)
    }

    @Test func aBlockedResetCoversTheReminderButKeepsTheAlert() {
        var returns = AnnouncedReturns()
        returns.block([Self.item])
        #expect(returns.covers(provider: "claude", resetsAt: Self.reset))
        #expect(!returns.contains(provider: "claude", alertKey: Self.key(), now: Self.reset + 60))
        returns.settle(now: Self.reset + 1_800)
        #expect(returns == AnnouncedReturns())
    }

    @Test func theSavedStatesSurviveARelaunch() throws {
        let defaults = try #require(UserDefaults(suiteName: "AnnouncedReturnsTests-\(UUID())"))
        var returns = Self.announced()
        returns.accept(PlannedReturn(provider: "codex", resetsAt: Self.reset), observedAt: Self.now)
        returns.cancel(PlannedReturn(provider: "codex", resetsAt: Self.reset), now: Self.now)
        returns.block([PlannedReturn(provider: "gemini", resetsAt: Self.reset)])
        returns.save(to: defaults)
        #expect(AnnouncedReturns.load(from: defaults) == returns)
        AnnouncedReturns().save(to: defaults)
        #expect(defaults.object(forKey: AnnouncedReturns.key) == nil)
    }

    @Test(arguments: ["", "x", "{}", #"{"entries":[{"state":"new"}],"blocked":[]}"#, "[]"])
    func unreadableStatesCountAsNone(_ text: String) throws {
        let defaults = try #require(UserDefaults(suiteName: "AnnouncedReturnsTests-\(UUID())"))
        defaults.set(Data(text.utf8), forKey: AnnouncedReturns.key)
        #expect(AnnouncedReturns.load(from: defaults) == AnnouncedReturns())
        #expect(AnnouncedReturns.load(from: nil) == AnnouncedReturns())
    }
}
