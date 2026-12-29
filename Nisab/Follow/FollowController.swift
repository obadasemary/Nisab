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
    let isEnabled: Bool

    @ObservationIgnored private let client: any ActivityClient
    @ObservationIgnored private let store: FollowStore
    @ObservationIgnored private let isSample: Bool
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let account: () async throws -> String
    @ObservationIgnored private var onOtherAccount: (() async -> Void)?
    @ObservationIgnored private var tail: Task<Void, Never>?
    @ObservationIgnored private var round = 0
    @ObservationIgnored private var stops = 0
    @ObservationIgnored private var newestLookup = 0
    @ObservationIgnored private var sent: (id: String, state: FollowState)?

    init(
        client: any ActivityClient, store: FollowStore, isSample: Bool, isEnabled: Bool = FollowFeature.isOn(),
        now: @escaping () -> Date = Date.init, account: @escaping () async throws -> String
    ) {
        self.client = client
        self.store = store
        self.isSample = isSample
        self.isEnabled = isEnabled
        self.now = now
        self.account = account
        choice = store.lastChoice ?? FollowChoice([])
    }

    static func sample(
        client: any ActivityClient, isEnabled: Bool = FollowFeature.isOn(), now: @escaping () -> Date = Date.init
    ) -> FollowController {
        FollowController(client: client, store: FollowStore(defaults: nil), isSample: true, isEnabled: isEnabled, now: now) { "" }
    }

    func connect(to repository: SnapshotRepository) {
        onOtherAccount = { [weak repository] in
            try? repository?.forget()
            await repository?.refresh()
        }
        repository.onFetched = { [weak self, weak repository] outcome in
            guard let self, store.followed != nil else { return }
            switch outcome {
            case .readings: await update(repository?.snapshot?.followReadings ?? [:])
            case .noRecord, .signedOut: await stop()
            }
        }
    }

    func start(_ choice: FollowChoice, readings: () async -> [String: FollowReading]?) async -> StartResult {
        guard isEnabled, !choice.providers.isEmpty else { return .failed }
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
            await leaveOtherAccount()
            round += 1
        }
        return await serialized { [round] controller in
            guard round == controller.round else { return .cancelled }
            return await controller.publish(choice, readings: readings, owner: Self.hash(owner))
        }
    }

    func update(_ readings: [String: FollowReading]) async {
        guard isEnabled, store.followed != nil else { return }
        let needsAccount = await serialized { await $0.publish(readings, keepsRows: false) }
        guard status == .following, await checkAccount(), needsAccount else { return }
        _ = await serialized { await $0.publish(readings, keepsRows: true) }
    }

    func stop() async {
        stops += 1
        await end()
    }

    private func end() async {
        round += 1
        store.stop()
        status = .off
        await serialized { controller in
            for follow in await controller.ownFollows() {
                await controller.client.remove(follow.id)
            }
        }
    }

    func forget() async {
        store.forget()
        choice = FollowChoice([])
        await stop()
    }

    func resume() async {
        guard isEnabled else { return }
        await serialized { controller in
            guard await controller.running() == nil, controller.store.followed == nil else { return }
            controller.status = controller.client.isAllowed ? .off : .notAllowed
        }
        guard status == .following, await checkAccount() else { return }
        _ = await serialized { await $0.publish([:], keepsRows: true) }
    }

    @discardableResult
    func checkAccount() async -> Bool {
        guard isEnabled, store.followed != nil else { return false }
        newestLookup += 1
        let lookup = newestLookup
        let round = round
        guard let current = try? await account(), lookup == newestLookup, round == self.round, store.followed != nil else { return false }
        guard Self.hash(current) != store.account else { return true }
        await leaveOtherAccount()
        return false
    }

    private func leaveOtherAccount() async {
        await end()
        await onOtherAccount?()
    }

    func dismissStopped() {
        guard status == .stoppedBySystem else { return }
        store.stop()
        status = .off
    }

    private func publish(_ choice: FollowChoice, readings: [String: FollowReading]?, owner: String) async -> StartResult {
        let round = round
        let running = await running()
        guard round == self.round else { return .cancelled }
        guard running != nil || readings != nil, let state = state(choice, readings: readings ?? [:], published: running?.state) else {
            return .noReading
        }
        store.follow(choice, account: owner)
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

    private func publish(_ readings: [String: FollowReading], keepsRows: Bool) async -> Bool {
        guard let running = await running(), let choice = store.followed,
              let state = state(choice, readings: readings, published: running.state) else { return false }
        guard keepsRows || state.rows.allSatisfy({ readings[$0.provider]?.observedAt == $0.observedAt }) else { return true }
        if running.state.needsUpdate(to: state, at: now()) { await send(state, to: running) }
        return false
    }

    private func state(_ choice: FollowChoice, readings: [String: FollowReading], published: FollowState?) -> FollowState? {
        FollowStateBuilder.state(choice: choice, readings: readings, published: published, oldReadingShows: .resetTimer, now: now())
    }

    private func send(_ state: FollowState, to follow: RunningFollow) async {
        sent = (follow.id, state)
        await client.update(follow.id, to: state)
    }

    private func ownFollows() async -> [RunningFollow] {
        await client.follows().filter { $0.isSample == isSample }
    }

    private func running() async -> RunningFollow? {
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

    private func serialized<Value: Sendable>(_ operation: @escaping @MainActor (FollowController) async -> Value) async -> Value {
        let previous = tail
        let task = Task { @MainActor in
            await previous?.value
            return await operation(self)
        }
        tail = Task { _ = await task.value }
        return await task.value
    }

    private static func hash(_ account: String) -> String {
        SHA256.hash(data: Data(account.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
