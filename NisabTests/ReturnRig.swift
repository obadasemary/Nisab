import Foundation
import NisabCore
import Synchronization
import Testing
import UserNotifications
@testable import Nisab

final class FakeReturnCenter: ReturnNotificationCenter {
    struct Refused: Error {}

    private struct State {
        var pending: [String: ReturnRequest] = [:]
        var added: [ReturnRequest] = []
        var removed: [String] = []
        var refused: Set<String> = []
        var gate: Gate?
        var refusesSilence = false
    }

    private let state = Mutex(State())

    var pending: [PlannedReturn] { state.withLock { $0.pending.values.map(\.item).sorted { $0.provider < $1.provider } } }
    var requests: [ReturnRequest] { state.withLock { Array($0.pending.values) } }
    var added: [ReturnRequest] { state.withLock(\.added) }
    var removed: [String] { state.withLock(\.removed) }

    func refuse(_ providers: String...) { state.withLock { $0.refused = Set(providers) } }
    func refuseSilence() { state.withLock { $0.refusesSilence = true } }
    func holdNextAdd(at gate: Gate) { state.withLock { $0.gate = gate } }
    func seed(_ request: ReturnRequest) { state.withLock { $0.pending[request.item.identifier] = request } }
    func deliver(_ provider: String) { state.withLock { $0.pending[PlannedReturn.identifierPrefix + provider] = nil } }

    func pendingReturns() async -> [ReturnRequest] { requests }

    func add(_ request: ReturnRequest) async throws {
        let gate = state.withLock { state in
            defer { state.gate = nil }
            return state.gate
        }
        await gate?.pass()
        try state.withLock {
            if $0.refused.contains(request.item.provider) || ($0.refusesSilence && !request.hasSound) { throw Refused() }
            $0.added.append(request)
            $0.pending[request.item.identifier] = request
        }
    }

    func remove(identifiers: [String]) async {
        state.withLock { state in
            state.removed += identifiers
            for identifier in identifiers { state.pending[identifier] = nil }
        }
    }
}

@MainActor
final class ReturnRig {
    struct Usage {
        var used = 85.0
        var resetsIn: TimeInterval = 7_200
        var week: Double?
    }

    nonisolated static let start = FollowRig.start
    nonisolated static let reset = start + 7_200

    let rig: FollowRig
    let center = FakeReturnCenter()
    let reminders = FakeFallbackCenter()
    let permission = FakeNotificationCenter(status: .authorized)
    private(set) var delegate = AppDelegate()
    private(set) var mode: DemoMode
    private(set) var returns: ReturnScheduler?
    var sound: ReturnSound
    var isActive = true

    init(settings: AlertSettings? = .defaults, isEnabled: Bool = true, sound: ReturnSound = .choice) throws {
        self.sound = sound
        rig = try FollowRig(isEnabled: isEnabled)
        if let settings { AlertSettingsMirror.write(settings, to: rig.defaults) }
        mode = rig.mode()
        connect()
    }

    var saved: AnnouncedReturns { AnnouncedReturns.load(from: rig.defaults) }
    var scheduler: ResetFallbackScheduler { delegate.scheduler }

    func relaunch(isEnabled: Bool = true) {
        rig.relaunch(isEnabled: isEnabled)
        connect()
    }

    private func connect() {
        let rig = rig
        mode = rig.mode(permission: NotificationPermission(client: permission) { true }) { [center, sound] live in
            guard live.follow.isEnabled else { return nil }
            let returns = ReturnScheduler(
                center: center, activities: rig.client, session: live, defaults: rig.defaults, sound: sound, isActive: { [weak self] in self?.isActive == true },
                now: { rig.now }
            )
            returns.connect()
            return returns
        }
        returns = mode.live.returns
        delegate = AppDelegate()
        delegate.settingsDefaults = rig.defaults
        delegate.refreshDeadline = .never
        delegate.scheduler = ResetFallbackScheduler(center: reminders, defaults: rig.defaults, now: { MainActor.assumeIsolated { rig.now } })
        DelegateWiring(demoMode: mode, setupProgress: SetupProgress(defaults: rig.defaults)).connect(delegate)
    }

    func publish(_ usages: [String: Usage], failed: [String] = [], at date: Date? = nil) throws {
        let format = ISO8601DateFormatter()
        let healthy = usages.sorted { $0.key < $1.key }.map { provider, usage in
            let week = usage.week.map {
                #","secondary":{"usedPercent":\#($0),"resetsAt":"\#(format.string(from: Self.start + 259_200))","windowMinutes":10080}"#
            }
            let session = #""primary":{"usedPercent":\#(usage.used),"resetsAt":"\#(format.string(from: Self.start + usage.resetsIn))","windowMinutes":300}"#
            return #"{"provider":"\#(provider)","usage":{\#(session)\#(week ?? "")}}"#
        }
        let broken = failed.map { #"{"provider":"\#($0)","error":"Timed out"}"# }
        rig.cloud.seed(CloudRecords.record(try UsageSnapshot(
            generatedAt: date ?? rig.now, cliVersion: "0.88.0", macName: "Studio", usageJSON: Data("[\((healthy + broken).joined(separator: ","))]".utf8)
        )))
    }

    func follow(_ providers: String..., usages: [String: Usage]? = nil) async throws {
        try publish(usages ?? Dictionary(uniqueKeysWithValues: providers.map { ($0, Usage()) }))
        #expect(await mode.startFollowing(FollowChoice(providers)) == .started)
    }

    func read(_ usages: [String: Usage], failed: [String] = [], after seconds: TimeInterval = 300) async throws {
        rig.advance(seconds)
        try publish(usages, failed: failed)
        await rig.repository.refresh()
    }

    func reconcile() async {
        await scheduler.reconcile(snapshot: rig.repository.snapshot, settings: AlertSettingsMirror.read(from: rig.defaults) ?? .defaults)
    }

    func change(_ settings: AlertSettings) async {
        AlertSettingsMirror.write(settings, to: rig.defaults)
        await returns?.plan()
    }

    func sounds(_ provider: String = "claude") -> Int {
        center.requests.count { $0.item.provider == provider && $0.hasSound }
            + rig.client.returns.count { $0.item.provider == provider && $0.item.resetsAt > rig.now && $0.hasSound && !$0.hasEnded }
    }

    func reminderResets() async -> [Date] { await reminders.pending.values.map(\.resetsAt) }

    nonisolated static func item(_ provider: String = "claude", at date: Date = reset) -> PlannedReturn {
        PlannedReturn(provider: provider, resetsAt: date)
    }

    nonisolated static func resetPayload(_ provider: String = "claude", at resetsAt: Date = reset) -> [AnyHashable: Any] {
        alertPayload(.sessionReset, provider: provider, resetsAt: resetsAt, firedAt: resetsAt + 60)
    }

    nonisolated static func alertPayload(_ rule: AlertRule, provider: String = "claude", resetsAt: Date = reset, firedAt: Date) -> [AnyHashable: Any] {
        let key = AlertKey.make(provider: provider, window: "session", rule: rule, threshold: rule == .sessionThreshold ? 80 : nil, resetsAt: resetsAt)
        let fields: [String: Any] = [
            "provider": provider, "windowResetsAt": NSNumber(value: resetsAt.timeIntervalSince1970), "firedAt": NSNumber(value: firedAt.timeIntervalSince1970),
        ]
        let query: [String: Any] = [
            "dbs": 2, "fo": 1, "rid": CloudRecords.Alert.prefix + key, "sid": "alert-created", "zid": "_defaultZone", "zoid": "_defaultOwner", "af": fields,
        ]
        return [
            "ck": ["ce": 2, "cid": "iCloud.com.SamuraiStudios.Nisab", "nid": "00000000-0000-0000-0000-000000000004", "qry": query] as [String: Any],
            "aps": ["content-available": 1],
        ]
    }

    func macAlertHasSound(_ provider: String = "claude", at resetsAt: Date = reset) -> Bool {
        let content = UNMutableNotificationContent()
        content.sound = .default
        content.userInfo = Self.resetPayload(provider, at: resetsAt)
        return RepeatedReset.quiet(content, announced: saved, now: rig.now).sound != nil
    }
}
