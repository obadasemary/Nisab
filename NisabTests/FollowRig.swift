import CloudKit
import Foundation
import NisabCore
import SwiftData
import Testing
@testable import Nisab

@MainActor
final class FollowRig {
    nonisolated static let start = Date(timeIntervalSince1970: 1_798_000_000)

    let client = FakeActivityClient()
    let account = FakeAccount()
    let cloud = FakeCloudStore()
    let alertStore = FakeAlertStore()
    let defaults: UserDefaults
    let container: ModelContainer
    let signOut = SignOut()
    let place = Place()
    private let clock = Clock()
    private var patience = Duration.never
    private(set) var repository: SnapshotRepository
    private(set) var follow: FollowController

    @MainActor
    private final class Clock {
        var now = FollowRig.start
    }

    @MainActor
    final class Place {
        var isInBackground = false
    }

    @MainActor
    final class SignOut {
        var isConfirmed = true
        var gate: Gate?

        func answer() async -> Bool {
            let isConfirmed = isConfirmed
            await gate?.pass()
            return isConfirmed
        }
    }

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "FollowRig-\(UUID())"))
        let configuration = ModelConfiguration(schema: NisabApp.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        container = try ModelContainer(for: NisabApp.schema, configurations: configuration)
        (repository, follow) = Self.make(
            cloud: cloud, container: container, client: client, account: account, defaults: defaults, clock: clock, signOut: signOut, place: place
        )
    }

    var now: Date { clock.now }

    func advance(_ seconds: TimeInterval) { clock.now += seconds }

    func relaunch() {
        (repository, follow) = Self.make(
            cloud: cloud, container: container, client: client, account: account, defaults: defaults, clock: clock, signOut: signOut,
            place: place, patience: patience
        )
    }

    func setPatience(_ patience: Duration) {
        self.patience = patience
        relaunch()
    }

    func mode(
        permission: NotificationPermission = NotificationPermission(), publisher: WidgetSnapshotPublisher? = nil, followRefresh: FollowRefresh? = nil,
        registrar: PushRegistrar? = nil, returns: (AppSession) -> ReturnScheduler? = { _ in nil }
    ) -> DemoMode {
        let context = container.mainContext
        var live = AppSession(
            container: container,
            repository: publisher.map { SnapshotRepository(store: cloud, context: context, widgetPublisher: $0) } ?? repository,
            costs: CostRepository(store: cloud, context: context),
            history: HistoryRepository(store: cloud, context: context),
            alerts: AlertsRepository(store: alertStore, context: context, defaults: defaults),
            budget: BudgetStore(defaults: defaults),
            permission: permission,
            remote: RemoteRepository(store: FakeRemoteStore(), snapshots: repository, defaults: defaults),
            follow: follow,
            sampleDate: nil
        )
        live.followRefresh = followRefresh
        live.registrar = registrar
        live.returns = returns(live)
        let sample = FollowController.sample(client: client) { self.now }
        return DemoMode(live: live, router: AppRouter(), sampleFollow: sample) { self.now }
    }

    func publish(_ used: [String: Double], failed: [String] = [], at date: Date? = nil, resetsIn: TimeInterval = 7_200) throws {
        cloud.seed(CloudRecords.record(try Self.snapshot(used, failed: failed, at: date ?? now, resetsAt: Self.start + resetsIn)))
    }

    @discardableResult
    func start(_ providers: String...) async -> FollowController.StartResult {
        await follow.start(FollowChoice(providers)) { [repository] in await repository.newFollowReadings() }
    }

    static func snapshot(_ used: [String: Double], failed: [String] = [], at date: Date, resetsAt: Date) throws -> UsageSnapshot {
        let reset = ISO8601DateFormatter().string(from: resetsAt)
        let healthy = used.sorted { $0.key < $1.key }.map {
            #"{"provider":"\#($0.key)","usage":{"primary":{"usedPercent":\#($0.value),"resetsAt":"\#(reset)","windowMinutes":300}}}"#
        }
        let broken = failed.map { #"{"provider":"\#($0)","error":"Timed out"}"# }
        return try UsageSnapshot(
            generatedAt: date, cliVersion: "0.88.0", macName: "Studio", usageJSON: Data("[\((healthy + broken).joined(separator: ","))]".utf8)
        )
    }

    private static func make(
        cloud: FakeCloudStore, container: ModelContainer, client: FakeActivityClient, account: FakeAccount, defaults: UserDefaults, clock: Clock,
        signOut: SignOut, place: Place, patience: Duration = .never
    ) -> (SnapshotRepository, FollowController) {
        let repository = SnapshotRepository(
            store: cloud, context: container.mainContext, now: { MainActor.assumeIsolated { clock.now } }, isSignedOut: { await signOut.answer() }
        )
        let follow = FollowController(
            client: client, store: FollowStore(defaults: defaults), isSample: false, now: { clock.now },
            patience: patience, isInBackground: { place.isInBackground }, account: { try await account.answer() }
        )
        follow.connect(to: repository)
        return (repository, follow)
    }
}

extension FollowState {
    var used: [String: Double] {
        Dictionary(uniqueKeysWithValues: rows.map { ($0.provider, $0.usedPercent) })
    }

    var providers: [String] { rows.map(\.provider) }
}
