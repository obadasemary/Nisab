import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Nisab

@Suite(.serialized) @MainActor struct KeepPlaceTests {
    @Test func listKeepsItsPlaceWhenTheWidthChanges() async throws {
        let screen = try ScreenHost { LimitsView() }
        defer { screen.close() }
        let list = try #require(await screen.listScrollView())
        list.contentOffset.y += 150
        await screen.settle()
        let scrolled = screen.distanceFromTop(list)
        #expect(scrolled > 100)

        await screen.resize(isWide: true)
        #expect(screen.navigationControllers.count == 2)
        #expect(await screen.listScrollView() === list)
        #expect(abs(screen.distanceFromTop(list) - scrolled) < 60)

        await screen.resize(isWide: false)
        #expect(screen.navigationControllers.count == 1)
        #expect(await screen.listScrollView() === list)
        #expect(abs(screen.distanceFromTop(list) - scrolled) < 60)
    }

    @Test func titleComesBackWhenTheWidthChanges() async throws {
        let screen = try ScreenHost { LimitsView() }
        defer { screen.close() }
        let list = try #require(await screen.listScrollView())
        let navigation = try #require(screen.navigationControllers.first)
        let largeTitleHeight = navigation.navigationBar.frame.height
        #expect(!navigation.isNavigationBarHidden)

        await screen.resize(isWide: true)
        #expect(navigation.isNavigationBarHidden)
        #expect(list.adjustedContentInset.top >= navigation.view.safeAreaInsets.top + 60)

        await screen.resize(isWide: false)
        #expect(await screen.waitUntil { !navigation.isNavigationBarHidden })
        #expect(navigation.topViewController?.navigationItem.title == String(localized: "Limits"))
        #expect(await screen.waitUntil { abs(navigation.navigationBar.frame.height - largeTitleHeight) < 1 })
    }

    @Test func swipedProviderAndBackSurviveFolding() async throws {
        let screen = try ScreenHost { LimitsView() }
        defer { screen.close() }
        screen.router.select("claude", in: .limits)
        try #require(await screen.waitUntil { screen.navigationControllers.first?.viewControllers.count == 2 })
        screen.router.notePaged("codex", in: .limits)

        await screen.resize(isWide: true)
        #expect(screen.router.limitsPath == ["codex"])
        #expect(await screen.waitUntil { screen.navigationControllers.first?.viewControllers.count == 1 })

        await screen.resize(isWide: false)
        #expect(await screen.waitUntil { screen.navigationControllers.first?.viewControllers.count == 2 })
        #expect(screen.router.limitsPath == ["codex"])
        let navigation = try #require(screen.navigationControllers.first)
        #expect(navigation.topViewController?.navigationItem.title == "Codex")

        navigation.popViewController(animated: false)
        #expect(await screen.waitUntil { screen.router.limitsPath.isEmpty })
        #expect(navigation.viewControllers.count == 1)
        #expect(navigation.topViewController?.navigationItem.largeTitleDisplayMode != .never)
    }

    @Test func detailsReturnToTheSectionThatWasAtTheTop() async throws {
        let screen = try ScreenHost { LimitsView() }
        defer { screen.close() }
        let details = ScrollPlaces.Screen.details("codex")
        let places = screen.router.places(in: .limits)
        screen.router.select("codex", in: .limits)
        try #require(await screen.waitUntil { screen.navigationControllers.first?.viewControllers.count == 2 })
        await screen.settle()
        places.save("costStats", in: details, isWide: false)

        await screen.resize(isWide: true)
        let wide = "wide, saved \(places.section(in: details) ?? "nothing"): \(screen.detailState)"
        #expect(await screen.waitUntil { (screen.detailDistanceFromTop ?? 0) > 50 }, "\(wide)")

        await screen.resize(isWide: false)
        let narrow = "narrow, saved \(places.section(in: details) ?? "nothing"): \(screen.detailState)"
        #expect(await screen.waitUntil { (screen.detailDistanceFromTop ?? 0) > 50 }, "\(narrow)")

        screen.router.openLimits(provider: "codex")
        await screen.settle()
        let distance = try #require(screen.detailDistanceFromTop)
        #expect(abs(distance) <= 1)
    }

    @Test func pageDotsStayAboveTheDetails() async throws {
        let screen = try ScreenHost { LimitsView() }
        defer { screen.close() }
        screen.router.select("claude", in: .limits)
        try #require(await screen.waitUntil { screen.pageDots.count == 1 && screen.detailDistanceFromTop != nil })
        let dots = try #require(screen.pageDots.first)
        let bar = try #require(screen.navigationControllers.first?.navigationBar)
        #expect(bar.convert(bar.bounds, to: nil).contains(dots.convert(dots.bounds, to: nil)))
        #expect(dots.numberOfPages == 3)
        #expect(dots.currentPage == 1)

        dots.currentPage = 0
        dots.sendActions(for: .valueChanged)
        #expect(await screen.waitUntil { screen.navigationControllers.first?.topViewController?.navigationItem.title == "Codex" })
        #expect(dots.currentPage == 0)
    }

    @Test func costReturnsToTheSectionThatWasAtTheTop() async throws {
        let screen = try ScreenHost { CostView() }
        defer { screen.close() }
        await screen.resize(isWide: true, addsSafeArea: true)
        try #require(await screen.waitUntil { screen.detailDistanceFromTop != nil })
        try #require(CardColumnsLayout.usesColumns(width: screen.detailContentWidth - 32, stacks: false), "wide Cost: \(screen.detailState)")
        screen.router.places(in: .cost).save("breakdown", in: .cost, isWide: true)

        await screen.resize(isWide: false)
        #expect(await screen.waitUntil { (screen.detailDistanceFromTop ?? 0) > 50 }, "narrow Cost: \(screen.detailState)")
    }

    @Test func panesFillTheirWidthBesideASideBar() async throws {
        let screen = try ScreenHost { LimitsView() }
        defer { screen.close() }
        await screen.resize(isWide: true)
        try #require(screen.navigationControllers.count == 2)
        let list = try #require(screen.navigationControllers.first)
        let details = try #require(screen.navigationControllers.last)
        let listWidth = screen.contentWidth(of: list)
        let detailsWidth = screen.contentWidth(of: details)
        try #require(listWidth > 0 && detailsWidth > 0)

        if screen.isRightToLeft {
            list.additionalSafeAreaInsets.left = 84
            details.additionalSafeAreaInsets.right = 84
        } else {
            list.additionalSafeAreaInsets.right = 84
            details.additionalSafeAreaInsets.left = 84
        }
        await screen.settle()
        #expect(screen.contentWidth(of: list) == listWidth)
        #expect(screen.contentWidth(of: details) == detailsWidth)
    }

    @Test func shareSheetClosesWhenItsButtonMoves() async throws {
        let screen = try ScreenHost { LimitsView() }
        defer { screen.close() }
        try #require(await screen.listScrollView() != nil)
        for isWide in [true, false] {
            let anchor = PopoverAnchor()
            let popover = try await screen.presentShareSheet(anchor: anchor)
            #expect(popover.delegate === anchor)
            await screen.resize(isWide: isWide)
            #expect(popover.delegate == nil)
            #expect(await screen.waitUntil { screen.window.rootViewController?.presentedViewController == nil }, "wide: \(isWide)")
        }
    }

    @Test func shareSheetOfAnotherTabStays() async throws {
        let screen = try ScreenHost { LimitsView() }
        defer { screen.close() }
        try #require(await screen.listScrollView() != nil)
        screen.router.selection = .cost
        let anchor = PopoverAnchor()
        try await screen.presentShareSheet(anchor: anchor)
        await screen.resize(isWide: true)
        #expect(screen.window.rootViewController?.presentedViewController is UIActivityViewController)
    }

    @Test func listFillsTheWindowOnAnIPhone() async throws {
        let screen = try ScreenHost { LimitsView() }
        defer { screen.close() }
        try #require(await screen.waitUntil { screen.navigationControllers.count == 1 })
        let view = try #require(screen.navigationControllers.first?.view)
        #expect(view.convert(view.bounds, to: nil) == screen.window.bounds)
    }
}

private final class PopoverAnchor: NSObject, UIPopoverPresentationControllerDelegate {}

@MainActor
private final class ScreenHost {
    let window: UIWindow
    let router = AppRouter()
    private let defaults: UserDefaults
    private let suite = UUID().uuidString

    init(@ViewBuilder content: () -> some View) throws {
        let session = try AppSession.demo(now: Date(timeIntervalSince1970: 1_798_000_000))
        let mode = DemoMode(live: session, router: router)
        mode.start()
        let sample = mode.activeSession
        defaults = try #require(UserDefaults(suiteName: suite))
        let view = content()
            .environment(mode)
            .environment(router)
            .environment(SetupProgress(defaults: defaults))
            .environment(CostPreferences(defaults: defaults))
            .environment(sample.repository)
            .environment(sample.costs)
            .environment(sample.history)
            .environment(sample.remote)
            .environment(sample.budget)
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: view)
        layout(isWide: false)
        window.makeKeyAndVisible()
    }

    var navigationControllers: [UINavigationController] {
        window.rootViewController.map(Self.navigationControllers) ?? []
    }

    var detailDistanceFromTop: CGFloat? {
        navigationControllers.last?.topViewController?.view.flatMap(visibleScrollView).map(distanceFromTop)
    }

    var pageDots: [UIPageControl] {
        window.rootViewController?.view.map(Self.pageDots) ?? []
    }

    var detailState: String {
        guard let view = navigationControllers.last?.topViewController?.view else { return "no page" }
        return Self.scrollViews(in: view)
            .map { "\(type(of: $0)) offset \($0.contentOffset) content \($0.contentSize) bounds \($0.bounds.size) inset \($0.adjustedContentInset.top)" }
            .joined(separator: "; ")
    }

    var detailContentWidth: CGFloat {
        navigationControllers.last.map(contentWidth) ?? 0
    }

    var isRightToLeft: Bool { window.effectiveUserInterfaceLayoutDirection == .rightToLeft }

    func contentWidth(of navigation: UINavigationController) -> CGFloat {
        navigation.topViewController?.view.flatMap(visibleScrollView)?.contentSize.width ?? 0
    }

    func listScrollView() async -> UIScrollView? {
        var found: UIScrollView?
        _ = await waitUntil {
            found = navigationControllers.first?.viewControllers.first?.view.flatMap { Self.scrollViews(in: $0).first { $0.contentSize.height > $0.bounds.height } }
            return found != nil
        }
        return found
    }

    func distanceFromTop(_ scrollView: UIScrollView) -> CGFloat {
        scrollView.contentOffset.y + scrollView.adjustedContentInset.top
    }

    func resize(isWide: Bool, addsSafeArea: Bool = false) async {
        layout(isWide: isWide, addsSafeArea: addsSafeArea)
        await settle()
    }

    @discardableResult
    func presentShareSheet(anchor: PopoverAnchor) async throws -> UIPopoverPresentationController {
        let root = try #require(window.rootViewController)
        let sheet = UIActivityViewController(activityItems: ["Nisab"], applicationActivities: nil)
        let popover = try #require(sheet.popoverPresentationController)
        popover.sourceView = root.view
        popover.delegate = anchor
        root.present(sheet, animated: false)
        try #require(await waitUntil { root.presentedViewController === sheet && !sheet.isBeingPresented })
        return popover
    }

    func settle() async {
        window.layoutIfNeeded()
        try? await Task.sleep(for: .milliseconds(300))
    }

    func waitUntil(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<100 {
            window.layoutIfNeeded()
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return condition()
    }

    func close() {
        window.rootViewController?.dismiss(animated: false)
        window.isHidden = true
        window.rootViewController = nil
        defaults.removePersistentDomain(forName: suite)
    }

    private func layout(isWide: Bool, addsSafeArea: Bool = false) {
        window.traitOverrides.horizontalSizeClass = isWide ? .regular : .compact
        let width: CGFloat = isWide ? 744 : 402
        window.frame = CGRect(x: 0, y: 0, width: width, height: 480)
        guard addsSafeArea else { return }
        window.layoutIfNeeded()
        window.frame.size.width = width + window.safeAreaInsets.left + window.safeAreaInsets.right
    }

    private static func navigationControllers(in controller: UIViewController) -> [UINavigationController] {
        if let navigation = controller as? UINavigationController { return [navigation] }
        return controller.children.flatMap(navigationControllers)
    }

    private func visibleScrollView(in view: UIView) -> UIScrollView? {
        Self.scrollViews(in: view).first {
            let frame = $0.convert($0.bounds, to: nil)
            return $0.contentSize.height > $0.bounds.height + 1 && window.bounds.contains(CGPoint(x: frame.midX, y: frame.midY))
        }
    }

    private static func pageDots(in view: UIView) -> [UIPageControl] {
        guard !view.isHidden, view.alpha > 0 else { return [] }
        return (view as? UIPageControl).map { [$0] } ?? view.subviews.flatMap(pageDots)
    }

    private static func scrollViews(in view: UIView) -> [UIScrollView] {
        (view as? UIScrollView).map { [$0] + view.subviews.flatMap(scrollViews) } ?? view.subviews.flatMap(scrollViews)
    }
}
