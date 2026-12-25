import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor
struct AppRouterTests {
    @Test func openSelectsAlertsAndPushesProvider() {
        let router = AppRouter()
        router.alertsPath = ["codex"]

        router.open(provider: "claude")

        #expect(router.selection == .alerts)
        #expect(router.alertsPath == ["claude"])
    }

    @Test func emptyPathShowsTheFirstProviderWithoutWritingIt() {
        let router = AppRouter()
        #expect(router.limitsSelection(providers: ["codex", "claude"]) == "codex")
        #expect(router.limitsPath.isEmpty)
        #expect(router.limitsSelection(providers: []) == nil)
        #expect(router.alertsSelection() == nil)
    }

    @Test func missingProviderFallsBack() {
        let router = AppRouter()
        router.select("gemini", in: .limits)
        #expect(router.limitsSelection(providers: ["codex", "claude"]) == "codex")
    }

    @Test(arguments: [AppRouter.Tab.limits, .alerts])
    func pagedProviderSurvivesWidening(tab: AppRouter.Tab) {
        let router = AppRouter()
        router.select("claude", in: tab)
        router.notePaged("codex", in: tab)
        #expect((tab == .limits ? router.limitsPath : router.alertsPath) == ["claude"])
        #expect((tab == .limits ? router.limitsSelection(providers: ["claude", "codex"]) : router.alertsSelection()) == "codex")
        router.adoptPaged(in: tab, providers: ["claude", "codex"])
        #expect((tab == .limits ? router.limitsPath : router.alertsPath) == ["codex"])
    }

    @Test func openingClearsThePagedProvider() {
        let router = AppRouter()
        router.openLimits(provider: "claude")
        router.notePaged("codex", in: .limits)
        router.openLimits(provider: "claude")
        #expect(router.limitsSelection(providers: ["claude", "codex"]) == "claude")
        router.open(provider: "claude")
        router.notePaged("codex", in: .alerts)
        router.open(provider: "claude")
        #expect(router.alertsSelection() == "claude")
    }

    @Test func goingBackToTheListForgetsThePagedProvider() {
        let router = AppRouter()
        router.select("claude", in: .limits)
        router.notePaged("codex", in: .limits)
        router.limitsPath = []
        #expect(router.limitsSelection(providers: ["claude", "codex"]) == "claude")
        router.adoptPaged(in: .limits, providers: ["claude", "codex"])
        #expect(router.limitsPath.isEmpty)
    }

    @Test func missingPagedProviderIsNotAdopted() {
        let router = AppRouter()
        router.select("claude", in: .limits)
        router.notePaged("gemini", in: .limits)
        router.adoptPaged(in: .limits, providers: ["codex", "claude"])
        #expect(router.limitsPath == ["claude"])
        #expect(router.limitsSelection(providers: ["codex", "claude", "gemini"]) == "claude")
    }

    @Test func openingWhileWideSurvivesFolding() {
        let router = AppRouter()
        router.select("claude", in: .limits)
        router.setWide(true, in: .limits, providers: ["claude", "codex"])
        router.openLimits(provider: "codex")
        router.setWide(false, in: .limits, providers: ["claude", "codex"])
        #expect(router.limitsPath == ["codex"])
        #expect(router.limitsSelection(providers: ["claude", "codex"]) == "codex")
    }

    @Test(arguments: [AppRouter.Tab.limits, .alerts])
    func wideListReadsAnEmptyPathAndIgnoresWrites(tab: AppRouter.Tab) {
        let router = AppRouter()
        router.select("claude", in: tab)
        #expect(router.listPath(in: tab, isWide: true).isEmpty)
        router.setListPath([], in: tab, isWide: true)
        #expect(router.listPath(in: tab, isWide: false) == ["claude"])
        router.setListPath([], in: tab, isWide: false)
        #expect(router.listPath(in: tab, isWide: false).isEmpty)
    }

    @Test(arguments: [AppRouter.Tab.limits, .alerts])
    func lateWritesFromTheNarrowLayoutAreIgnored(tab: AppRouter.Tab) {
        let router = AppRouter()
        let providers = ["claude", "codex"]
        router.select("claude", in: tab)
        router.notePaged("codex", in: tab)
        router.setWide(true, in: tab, providers: providers)
        router.notePaged("claude", in: tab)
        router.setListPath([], in: tab, isWide: false)
        #expect(router.listPath(in: tab, isWide: false) == ["codex"])
        router.setWide(false, in: tab, providers: providers)
        router.setListPath([], in: tab, isWide: false)
        #expect(router.listPath(in: tab, isWide: false).isEmpty)
    }

    @Test func openingStartsAtTheTop() {
        let router = AppRouter()
        func save(in tab: AppRouter.Tab) { router.places(in: tab).save("credits", in: .details("codex")) }
        func place(in tab: AppRouter.Tab) -> String? { router.places(in: tab).section(in: .details("codex")) }

        save(in: .limits)
        router.openLimits(provider: "codex")
        #expect(place(in: .limits) == nil)

        save(in: .alerts)
        router.open(provider: "codex")
        #expect(place(in: .alerts) == nil)

        save(in: .limits)
        router.select("codex", in: .limits, shown: "claude")
        #expect(place(in: .limits) == nil)

        save(in: .limits)
        router.setListPath([], in: .limits, isWide: false)
        #expect(place(in: .limits) == nil)
    }

    @Test func openingClearsTheOtherTabOnlyWhenItsPageIsRebuilt() {
        let router = AppRouter()
        let places = router.places(in: .limits)
        places.save("credits", in: .details("codex"))
        router.open(provider: "claude")
        #expect(places.section(in: .details("codex")) == nil)

        router.setWide(true, in: .limits, providers: ["codex"])
        places.save("credits", in: .details("codex"), isWide: true)
        router.open(provider: "claude")
        #expect(places.section(in: .details("codex")) == "credits")
    }

    @Test func layoutChangesAndTheShownProviderKeepThePlace() {
        let router = AppRouter()
        router.select("claude", in: .limits)
        router.notePaged("codex", in: .limits)
        router.places(in: .limits).save("credits", in: .details("codex"))
        router.setWide(true, in: .limits, providers: ["claude", "codex"])
        router.select("codex", in: .limits, shown: "codex")
        #expect(router.places(in: .limits).section(in: .details("codex")) == "credits")
        #expect(router.places(in: .alerts).section(in: .details("codex")) == nil)
    }

    @Test func firstProviderKeepsItsPlaceThroughTheList() {
        let router = AppRouter()
        let places = router.places(in: .limits)
        router.setWide(true, in: .limits, providers: ["codex"])
        places.save("credits", in: .details("codex"), isWide: true)
        router.setWide(false, in: .limits, providers: ["codex"])
        #expect(places.restore(in: .details("codex"), isWide: true) == "credits")
    }

    @Test func chosenProviderKeepsItsPlaceForThePageThatOpens() {
        let router = AppRouter()
        let places = router.places(in: .limits)
        router.select("codex", in: .limits)
        router.setWide(true, in: .limits, providers: ["codex"])
        places.save("credits", in: .details("codex"), isWide: true)
        router.setWide(false, in: .limits, providers: ["codex"])
        #expect(places.restore(in: .details("codex"), isWide: false) == "credits")
    }

    @Test func openingOneTabLeavesTheOtherTabsDetailsAlone() {
        let router = AppRouter()
        router.openLimits(provider: "codex")
        #expect(router.openCount(in: .limits) == 1)
        #expect(router.openCount(in: .alerts) == 0)
        router.open(provider: "codex")
        #expect(router.openCount(in: .limits) == 1)
        #expect(router.openCount(in: .alerts) == 1)
    }

    @Test func calendarFormSurvivesLayoutChangesAndClosesWhenAnotherScreenOpens() throws {
        let line = CreditsCardLine(
            label: "Reset", value: "1", secondary: nil,
            resetCredits: ResetCredits(available: 1, nextExpiresAt: .now.addingTimeInterval(864_000))
        )
        let event = try #require(ResetCreditCalendarEvent(line: line, providerName: "Codex", now: .now))
        let router = AppRouter()

        router.calendarDraft = CalendarDraft(event: event)
        router.setWide(true, in: .limits, providers: ["codex"])
        router.setWide(false, in: .limits, providers: ["codex"])
        #expect(router.calendarDraft?.event == event)

        router.openLimits(provider: "codex")
        #expect(router.calendarDraft == nil)
        router.calendarDraft = CalendarDraft(event: event)
        router.open(provider: "codex")
        #expect(router.calendarDraft == nil)
        router.calendarDraft = CalendarDraft(event: event)
        router.resetPaths()
        #expect(router.calendarDraft == nil)
    }
}
