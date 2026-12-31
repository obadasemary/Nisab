import CryptoKit
import Foundation
import NisabCore
import Observation
import os

@Observable @MainActor
final class FollowController {
    enum Status: Equatable { case off, following, stoppedBySystem, notAllowed }
    enum StartResult: Equatable { case started, notAllowed, noReading, failed, cancelled }

    private static let logger = Logger(subsystem: "com.SamuraiStudios.Nisab", category: "follow")

    private(set) var status = Status.off
    private(set) var choice: FollowChoice
    private(set) var settings: FollowSettings

    @ObservationIgnored private(set) var progress = Progress()
    @ObservationIgnored var onFollowing: ((Bool) async -> Void)?
    @ObservationIgnored var onStop: ((_ forgetsReturns: Bool) async -> Void)?
    @ObservationIgnored var hasReturns: () -> Bool = { false }

    @ObservationIgnored private let client: any ActivityClient
    @ObservationIgnored private let store: FollowStore
    @ObservationIgnored private let isSample: Bool
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let patience: Duration
    @ObservationIgnored private let account: () async throws -> String
    @ObservationIgnored private var onOtherAccount: (() async -> Void)?
    @ObservationIgnored private var tail: Task<Void, Never>?
    @ObservationIgnored private var round = 0
    @ObservationIgnored private var stops = 0
    @ObservationIgnored private var newestLookup: Task<Bool?, Never>?
    @ObservationIgnored private var lookups = 0
    @ObservationIgnored private var heldRows: [FollowRow] = []
    @ObservationIgnored private var sent: (id: String, state: FollowState)?

    init(
        client: any ActivityClient, store: FollowStore, isSample: Bool,
        now: @escaping () -> Date = Date.init, patience: Duration = .seconds(2), account: @escaping () async throws -> String
    ) {
        self.client = client
        self.store = store
        self.isSample = isSample
        self.now = now
        self.patience = patience
        self.account = account
        choice = store.lastChoice ?? FollowChoice([])
        settings = store.settings
    }

    static func sample(client: any ActivityClient, now: @escaping () -> Date = Date.init) -> FollowController {
        FollowController(client: client, store: FollowStore(defaults: nil), isSample: true, now: now) { "" }
    }

    struct Progress: Equatable {
        var answers = 0
        var sends = 0
        var sentAt: Date?
    }

    enum AlertResult: String { case updated, unchanged, failed, noActivity = "none" }

    fileprivate enum KeptRows { case wait, drop, show }
    fileprivate enum Publication { case sent, unchanged, waiting }

    func connect(to repository: SnapshotRepository) {
        onOtherAccount = { [weak repository] in
            try? repository?.forget()
            await repository?.refresh()
        }
        repository.onFetched = { [weak self] outcome, snapshot in
            guard let self, store.followed != nil else { return }
            switch outcome {
            case .readings: await update(snapshot?.followReadings ?? [:])
            case .noRecord, .signedOut: await stop()
            }
        }
    }

    var isFollowed: Bool { status == .following || (status == .off && store.followed != nil) }

    var announcedChoice: FollowChoice? { status == .following ? store.followed : nil }

    func alertResult(since earlier: Progress) -> AlertResult {
        guard isFollowed else { return .noActivity }
        if progress.sends != earlier.sends { return .updated }
        return progress.answers == earlier.answers ? .failed : .unchanged
    }

    func start(_ choice: FollowChoice, readings: () async -> [String: FollowReading]?) async -> StartResult {
        guard !choice.providers.isEmpty else { return .failed }
        let result = await begin(choice, readings: readings)
        await reportFollowing()
        return result
    }

    private func begin(_ choice: FollowChoice, readings: () async -> [String: FollowReading]?) async -> StartResult {
        guard client.isAllowed else {
            status = .notAllowed
            return .notAllowed
        }
        let stops = stops
        if store.followed != nil { await checkAccount() }
        guard stops == self.stops else { return .cancelled }
        var round = round
        guard let owner = try? await account() else { return round == self.round ? .noReading : .cancelled }
        let readings = await readings()
        let confirmed = try? await account()
        guard round == self.round else { return .cancelled }
        guard confirmed == owner else { return .noReading }
        if let saved = store.account, saved != Self.hash(owner) {
            await leaveOtherAccount(alwaysRefreshes: true)
            round += 1
        }
        return await serialized { [round] controller in
            guard round == controller.round else { return .cancelled }
            return await controller.publish(choice, readings: readings, owner: Self.hash(owner))
        }
    }

    func update(_ readings: [String: FollowReading]) async {
        guard store.followed != nil else { return }
        progress.answers += 1
        let round = round
        let owner = store.account
        let isWaiting = await send(readings, keptRows: .wait, round: round, owner: owner) == .waiting
        await reportFollowing()
        guard status == .following else { return }
        let lookup = Task { await checkAccount() }
        if isWaiting, (try? await firstAnswer(within: patience) { await lookup.value }) != true {
            await send(readings, keptRows: .drop, round: round, owner: owner)
        }
        guard await lookup.value, isWaiting else { return }
        await send(readings, keptRows: .show, round: round, owner: owner)
    }

    func stop(forgetsReturns: Bool = false) async {
        stops += 1
        await end(forgetsReturns: forgetsReturns)
    }

    private func end(forgetsReturns: Bool) async {
        round += 1
        store.stop()
        status = .off
        heldRows = []
        let removal = enqueue { controller in
            for follow in await controller.ownFollows() {
                await controller.client.remove(follow.id)
            }
        }
        await onStop?(forgetsReturns)
        await removal.value
        await reportFollowing()
    }

    func forget() async {
        store.forget()
        choice = FollowChoice([])
        await stop(forgetsReturns: true)
    }

    func isRunning() async -> Bool {
        await serialized { controller in
            guard await controller.running() == nil, controller.store.followed == nil else { return }
            controller.status = controller.client.isAllowed ? .off : .notAllowed
        }
        await reportFollowing()
        return status == .following
    }

    func resume() async {
        guard await isRunning() else {
            if hasReturns() { await checkAccount() }
            return
        }
        guard await checkAccount() else { return }
        _ = await serialized { await $0.publish([:], keptRows: .show) }
    }

    @discardableResult
    func checkAccount() async -> Bool {
        var lookup = Task { await isSameAccount() }
        newestLookup = lookup
        while true {
            if let isSame = await lookup.value { return isSame }
            guard let newestLookup, newestLookup != lookup else { return false }
            lookup = newestLookup
        }
    }

    private func isSameAccount() async -> Bool? {
        guard hasAccount else { return false }
        lookups += 1
        let lookup = lookups
        let round = round
        let current = try? await account()
        guard lookup == lookups else { return nil }
        guard let current, round == self.round, hasAccount else { return false }
        guard Self.hash(current) != store.account else { return true }
        await leaveOtherAccount()
        return false
    }

    private func leaveOtherAccount(alwaysRefreshes: Bool = false) async {
        let refreshes = alwaysRefreshes || store.followed != nil
        await end(forgetsReturns: true)
        if refreshes { await onOtherAccount?() }
    }

    private var hasAccount: Bool { store.followed != nil || (store.account != nil && hasReturns()) }

    @discardableResult
    func change(_ settings: FollowSettings) -> Task<Void, Never> {
        guard settings != self.settings else { return Task {} }
        self.settings = settings
        store.settings = settings
        return Task {
            await showSettings()
            await reportFollowing()
        }
    }

    func dismissStopped() {
        guard status == .stoppedBySystem else { return }
        store.stop(keepsAccount: hasReturns())
        status = .off
    }
}

private extension FollowController {
    func reportFollowing() async {
        guard status != .off || store.followed == nil else { return }
        await onFollowing?(status == .following)
    }

    func publish(_ choice: FollowChoice, readings: [String: FollowReading]?, owner: String) async -> StartResult {
        let round = round
        let running = await running()
        guard round == self.round else { return .cancelled }
        guard running != nil || readings != nil, let state = state(choice, readings: readings ?? [:], published: running.map(withHeldRows)) else {
            return .noReading
        }
        store.follow(choice, account: owner)
        heldRows = []
        if let running {
            await send(state, to: running)
        } else {
            do {
                try await client.start(state, isSample: isSample, startedAt: now())
            } catch {
                Self.logger.error("Could not start the Live Activity: \(error.localizedDescription, privacy: .public)")
                if round == self.round {
                    store.stop()
                    status = .off
                }
                return .failed
            }
        }
        guard round == self.round else { return .cancelled }
        self.choice = choice
        status = .following
        return .started
    }

    func showSettings() async {
        guard store.followed != nil else { return }
        await serialized { controller in
            guard let running = await controller.running(), let choice = controller.store.followed,
                  let next = controller.state(
                      FollowChoice(running.state.rows.map(\.provider)), readings: [:], published: running.state, shows: controller.settings.oldReadingShows(for: choice)
                  ),
                  next.oldReadingShows != running.state.oldReadingShows || next.look != running.state.look
            else { return }
            await controller.send(next, to: running)
        }
    }

    @discardableResult
    func send(_ readings: [String: FollowReading], keptRows: KeptRows, round: Int, owner: String?) async -> Publication {
        let publication = await serialized { controller -> Publication in
            guard round == controller.round, owner == controller.store.account else { return .unchanged }
            return await controller.publish(readings, keptRows: keptRows)
        }
        if publication == .sent {
            progress.sends += 1
            progress.sentAt = now()
        }
        return publication
    }

    func publish(_ readings: [String: FollowReading], keptRows: KeptRows) async -> Publication {
        guard let running = await running(), let choice = store.followed,
              var next = state(choice, readings: readings, published: withHeldRows(running)) else { return .unchanged }
        let kept = next.rows.filter { readings[$0.provider]?.observedAt != $0.observedAt }
        if !kept.isEmpty, keptRows != .show {
            guard keptRows == .drop, let fresh = withoutRows(kept, of: next, readings: readings, published: running.state) else { return .waiting }
            next = fresh
            heldRows = kept
        } else {
            heldRows = []
        }
        guard running.state.needsUpdate(to: next, at: now()) else { return .unchanged }
        await send(next, to: running)
        return .sent
    }

    func withoutRows(
        _ kept: [FollowRow], of state: FollowState, readings: [String: FollowReading], published: FollowState
    ) -> FollowState? {
        let fresh = state.rows.filter { !kept.contains($0) }
        guard let newest = fresh.map(\.observedAt).max(), kept.allSatisfy({ $0.observedAt <= newest }) else { return nil }
        return self.state(FollowChoice(fresh.map(\.provider)), readings: readings, published: published, shows: state.oldReadingShows)
    }

    func withHeldRows(_ running: RunningFollow) -> FollowState {
        let missing = heldRows.filter { row in !running.state.rows.contains { $0.provider == row.provider } }
        guard !missing.isEmpty else { return running.state }
        return FollowState(rows: running.state.rows + missing, preparedAt: running.state.preparedAt, oldReadingShows: running.state.oldReadingShows)
    }

    func state(
        _ choice: FollowChoice, readings: [String: FollowReading], published: FollowState?, shows: OldReadingShows? = nil
    ) -> FollowState? {
        FollowStateBuilder.state(
            choice: choice, readings: readings, published: published, oldReadingShows: shows ?? settings.oldReadingShows(for: choice), now: now()
        )?.looking(settings.look)
    }

    func send(_ state: FollowState, to follow: RunningFollow) async {
        sent = (follow.id, state)
        await client.update(follow.id, to: state)
    }

    func ownFollows() async -> [RunningFollow] {
        await client.follows().filter { $0.isSample == isSample }
    }

    func running() async -> RunningFollow? {
        var newest: RunningFollow?
        for follow in await ownFollows().sorted(by: { $0.startedAt > $1.startedAt }) {
            if newest == nil, !follow.hasEnded, store.followed != nil {
                newest = follow
            } else {
                await client.remove(follow.id)
            }
        }
        guard store.followed != nil else { return nil }
        guard let newest else {
            status = client.isAllowed ? .stoppedBySystem : .notAllowed
            return nil
        }
        status = .following
        guard let sent, sent.id == newest.id, sent.state.preparedAt > newest.state.preparedAt else { return newest }
        return RunningFollow(id: newest.id, isSample: isSample, startedAt: newest.startedAt, state: sent.state, hasEnded: false)
    }

    func serialized<Value: Sendable>(_ operation: @escaping @MainActor (FollowController) async -> Value) async -> Value {
        await enqueue(operation).value
    }

    func enqueue<Value: Sendable>(_ operation: @escaping @MainActor (FollowController) async -> Value) -> Task<Value, Never> {
        let previous = tail
        let task = Task { @MainActor in
            await previous?.value
            return await operation(self)
        }
        tail = Task { _ = await task.value }
        return task
    }

    static func hash(_ account: String) -> String {
        SHA256.hash(data: Data(account.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
