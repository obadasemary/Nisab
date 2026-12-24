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
}
