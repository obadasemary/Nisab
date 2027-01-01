import Foundation
import NisabCore
import SwiftUI
import Testing
import UIKit
@testable import Nisab

@Suite(.serialized) @MainActor
struct SurfacePictureTests {
    private nonisolated static let directory = ProcessInfo.processInfo.environment["NISAB_SURFACE_DIR"]
    private nonisolated static let language = DisplayLocale.current.language.languageCode?.identifier ?? "en"

    @Test(.enabled(if: directory != nil), arguments: SurfaceScreen.Place.allCases, [DynamicTypeSize.large, .accessibility3])
    func writesTheScreensWhenAsked(_ place: SurfaceScreen.Place, _ size: DynamicTypeSize) async throws {
        let screen = try await SurfaceScreen(place, size: size)
        defer { screen.close() }
        for style in [UIUserInterfaceStyle.light, .dark] {
            try write(try await screen.picture(style), "screen-\(place.rawValue)-\(size == .large ? "normal" : "large")-\(style == .dark ? "dark" : "light")")
        }
    }

    @Test(.enabled(if: directory != nil), arguments: [ColorScheme.light, .dark], [DynamicTypeSize.large, .accessibility3])
    func writesTheActivitiesWhenAsked(_ colorScheme: ColorScheme, _ size: DynamicTypeSize) throws {
        let page = SurfaceActivities(locale: FollowSamples.locale(Self.language))
            .displayEnvironment(locale: FollowSamples.locale(Self.language))
            .environment(\.colorScheme, colorScheme)
            .dynamicTypeSize(size)
        let renderer = ImageRenderer(content: page)
        renderer.scale = 2
        let name = "activities-\(size == .large ? "normal" : "large")-\(colorScheme == .dark ? "dark" : "light")"
        try write(try #require(renderer.uiImage?.pngData()), name)
    }

    private func write(_ picture: Data, _ name: String) throws {
        let directory = URL(fileURLWithPath: try #require(Self.directory), isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try picture.write(to: directory.appending(path: "\(Self.language)-\(name).png"))
    }
}

struct SurfaceActivities: View {
    let locale: Locale

    private static let columns: [[(String, FollowState)]] = [
        [
            ("one", FollowSamples.state([.current], week: .current)), ("three", FollowSamples.state([.current, .runOut, .shouldBeBack], week: .current)),
            ("weekly", FollowSamples.state([.weeklyUsedUp, .days], week: .current)),
        ],
        [
            ("one limit", FollowSamples.state([.current, .runOut])), ("old", FollowSamples.state([.old], week: .current)),
            ("five", FollowSamples.state([.current, .old, .runOut, .shouldBeBack, .days], week: .current)),
        ],
    ]

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            ForEach(Array(Self.columns.enumerated()), id: \.offset) { _, column in
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(column, id: \.0) { title, state in
                        let picture = FollowPicture(title: title, state: state)
                        picture.lockScreen
                        picture.expanded
                        HStack {
                            picture.island(isNarrow: false)
                            picture.minimal
                        }
                    }
                }
            }
            VStack(spacing: 16) {
                ForEach([false, true], id: \.self) { isLate in
                    let item = PlannedReturn(provider: "claude", resetsAt: FollowSamples.evening)
                    ReturnLockScreenView(item: item, isLate: isLate)
                        .frame(width: FollowPreview.width)
                        .background(Color(uiColor: .secondarySystemBackground), in: .rect(cornerRadius: 24))
                    ReturnLockScreenView(item: item, isLate: isLate, place: .expanded)
                        .frame(width: FollowPreview.width)
                        .background(.black, in: .rect(cornerRadius: 40))
                        .environment(\.colorScheme, .dark)
                    HStack {
                        ForEach([FollowCompactView.Side.leading, .trailing, .minimal], id: \.self) { side in
                            ReturnCompactView(item: item, isLate: isLate, side: side)
                        }
                    }
                    .padding(8)
                    .background(.black, in: .capsule)
                    .environment(\.colorScheme, .dark)
                }
            }
        }
        .padding(20)
        .background(Color(uiColor: .systemGray4))
    }
}

@MainActor
final class SurfaceScreen {
    enum Place: String, CaseIterable, Sendable {
        case limits, limitsWide, details, cost, alerts, settings, checklist, island, follow
    }

    static let now = Date(timeIntervalSince1970: 1_798_747_200)

    private let window: UIWindow
    private let defaults: UserDefaults
    private let suite = "SurfaceScreen-\(UUID())"

    init(_ place: Place, size: DynamicTypeSize = .large, height: CGFloat = 1_900) async throws {
        defaults = try #require(UserDefaults(suiteName: suite))
        let router = AppRouter()
        let store = FollowStore(defaults: defaults)
        let follow = FollowController(client: FakeActivityClient(), store: store, isSample: false) { "A" }
        let session = try AppSession.demo(now: Self.now, follow: follow)
        let mode = DemoMode(live: session, router: router, sampleFollow: follow) { Self.now }
        if place != .checklist { mode.start() }
        let sample = mode.activeSession
        let view = Self.view(place, session: sample, follow: follow)
            .environment(mode)
            .environment(router)
            .environment(SetupProgress(defaults: defaults))
            .environment(CostPreferences(defaults: defaults))
            .environment(sample.repository)
            .environment(sample.costs)
            .environment(sample.history)
            .environment(sample.alerts)
            .environment(sample.permission)
            .environment(sample.remote)
            .environment(sample.budget)
            .dynamicTypeSize(size)
            .displayEnvironment()
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: view)
        window.traitOverrides.horizontalSizeClass = place == .limitsWide ? .regular : .compact
        window.frame = CGRect(x: 0, y: 0, width: place == .limitsWide ? 1_024 : 402, height: place == .limitsWide ? 1_366 : height)
        window.makeKeyAndVisible()
        if place == .details { router.select("codex", in: .limits) }
        try await Task.sleep(for: .milliseconds(900))
    }

    private static func view(_ place: Place, session: AppSession, follow: FollowController) -> AnyView {
        switch place {
        case .limits, .limitsWide, .details: AnyView(LimitsView())
        case .cost: AnyView(CostView())
        case .alerts: AnyView(AlertsView())
        case .settings: AnyView(SettingsView(session: session))
        case .checklist:
            AnyView(ScrollView { SetupChecklistView(model: SetupChecklistModel(setup: PhoneSetup(heartbeat: nil, snapshot: nil))).padding(16) })
        case .island: AnyView(NavigationStack { FollowLookView(follow: follow, hasIsland: true) })
        case .follow: AnyView(FollowSheet(follow: follow, providers: ["claude", "codex", "cursor"]) { true })
        }
    }

    func picture(_ style: UIUserInterfaceStyle) async throws -> Data {
        window.overrideUserInterfaceStyle = style
        try await Task.sleep(for: .milliseconds(500))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        return try #require(image.pngData())
    }

    func close() {
        window.isHidden = true
        window.rootViewController = nil
        window.windowScene = nil
        defaults.removePersistentDomain(forName: suite)
    }
}
