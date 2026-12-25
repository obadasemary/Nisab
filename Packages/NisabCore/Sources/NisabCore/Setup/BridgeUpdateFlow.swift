#if os(macOS)
import Foundation
import Observation

@Observable
@MainActor
public final class BridgeUpdateFlow {
    public enum Choice: Sendable {
        case install, later, skip
    }

    public enum Failure: Equatable, Sendable {
        case check, offline, notVerified, noPermission, install
    }

    public enum Step: Equatable, Sendable {
        case idle, checking, upToDate, noRelease
        case notInApplications
        case available(version: String)
        case availableOnPage(version: String, page: URL)
        case needsNewerMacOS(version: String, minimum: String)
        case downloading(received: UInt64, expected: UInt64)
        case preparing
        case ready(version: String)
        case finishingSync, installing
        case failed(Failure, detail: String)
    }

    public private(set) var step = Step.idle
    public private(set) var offeredVersion: String?
    public private(set) var checksNext = false
    public private(set) var isPostponed = false

    @ObservationIgnored public var show: (_ inFront: Bool) -> Void = { _ in }
    @ObservationIgnored public var hide: () -> Void = {}
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var reply: ((Choice) -> Void)?
    @ObservationIgnored private var cancel: (() -> Void)?
    @ObservationIgnored private var acknowledge: (() -> Void)?
    static let announcedKey = "announcedUpdate"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var isBusy: Bool { step != .idle }
    public var isShown: Bool { isBusy && !isPostponed }

    public var isReady: Bool {
        if case .ready = step { true } else { false }
    }

    public var isRestarting: Bool { step == .finishingSync || step == .installing }

    public var canClose: Bool {
        switch step {
        case .preparing, .finishingSync, .installing: false
        default: true
        }
    }

    public func check(cancel: (() -> Void)? = nil) {
        clearPending()
        self.cancel = cancel
        guard step != .checking else { return }
        step = .checking
        show(true)
    }

    public func checkNext() {
        check()
        checksNext = true
    }

    public func found(_ version: String, page: URL? = nil, userInitiated: Bool, reply: @escaping (Choice) -> Void) {
        let isAskedFor = userInitiated || step == .checking
        offeredVersion = version
        guard isAskedFor || defaults.string(forKey: Self.announcedKey) != version else { return reply(.later) }
        clearPending()
        self.reply = reply
        defaults.set(version, forKey: Self.announcedKey)
        step = page.map { .availableOnPage(version: version, page: $0) } ?? .available(version: version)
        show(isAskedFor)
    }

    public func finish(_ result: Step, acknowledge: (() -> Void)? = nil) {
        clearPending()
        self.acknowledge = acknowledge
        if result == .upToDate { offeredVersion = nil }
        let isAskedFor = step == .checking || step == .idle
        step = result
        show(isAskedFor)
    }

    public func fail(_ error: any Error, acknowledge: (() -> Void)? = nil) {
        let error = error as NSError
        guard !BridgeUpdateError.isCancellation(error) else {
            dismissed()
            acknowledge?()
            return
        }
        let isChecking = step == .checking || step == .idle
        finish(BridgeUpdateError.step(for: error, isChecking: isChecking), acknowledge: acknowledge)
    }

    public func ready(_ version: String? = nil, reply: @escaping (Choice) -> Void) {
        clearPending()
        self.reply = reply
        offeredVersion = version ?? offeredVersion
        defaults.removeObject(forKey: Self.announcedKey)
        step = .ready(version: offeredVersion ?? "")
        show(false)
    }

    public func reveal() {
        isPostponed = false
        show(true)
    }

    public func choose(_ choice: Choice) {
        guard let reply else { return }
        if isReady, choice != .install { return postpone() }
        let wasReady = isReady
        clearPending()
        switch choice {
        case .install where wasReady:
            step = .finishingSync
            show(true)
        case .install:
            step = .downloading(received: 0, expected: 0)
        case .later:
            dismissed()
        case .skip:
            offeredVersion = nil
            dismissed()
        }
        reply(choice)
    }

    public func downloadStarted(cancel: @escaping () -> Void) {
        clearPending()
        self.cancel = cancel
        step = .downloading(received: 0, expected: 0)
    }

    public func downloadExpects(_ length: UInt64) {
        guard case .downloading(let received, _) = step else { return }
        step = .downloading(received: received, expected: length)
    }

    public func downloadReceived(_ length: UInt64) {
        guard case .downloading(let received, let expected) = step else { return }
        step = .downloading(received: received + length, expected: expected)
    }

    public func prepare() {
        clearPending()
        step = .preparing
    }

    public func finishSync() {
        step = .finishingSync
    }

    public func install() {
        step = .installing
    }

    public func dismissed() {
        guard !checksNext else { return }
        clearPending()
        guard isBusy else { return }
        step = .idle
        hide()
    }

    public func close() {
        guard canClose else { return }
        guard !isReady else { return postpone() }
        let actions = (reply, cancel, acknowledge)
        clearPending()
        dismissed()
        actions.0?(.later)
        actions.1?()
        actions.2?()
    }

    public func retry() {
        let acknowledge = acknowledge
        checkNext()
        acknowledge?()
    }

    private func postpone() {
        guard !isPostponed else { return }
        isPostponed = true
        hide()
    }

    private func clearPending() {
        isPostponed = false
        reply = nil
        cancel = nil
        acknowledge = nil
        checksNext = false
    }
}

public extension BridgeUpdateFlow.Step {
    var downloadedFraction: Double? {
        guard case .downloading(let received, let expected) = self, expected > 0 else { return nil }
        return min(1, Double(received) / Double(expected))
    }
}

enum BridgeUpdateError {
    static let domain = "SUSparkleErrorDomain"
    private static let locations: Set<Int> = [1003, 1005]
    private static let signatures: Set<Int> = [3001, 3002]
    private static let permissions: Set<Int> = [4001, 4012]
    private static let cancellations: Set<Int> = [4007, 4008]

    static func isCancellation(_ error: NSError) -> Bool {
        error.domain == domain && cancellations.contains(error.code)
    }

    static func step(for error: NSError, isChecking: Bool) -> BridgeUpdateFlow.Step {
        let chain = chain(of: error)
        let codes = Set(chain.filter { $0.domain == domain }.map(\.code))
        let failure: BridgeUpdateFlow.Failure
        if !codes.isDisjoint(with: locations) {
            return .notInApplications
        } else if !codes.isDisjoint(with: signatures) {
            failure = .notVerified
        } else if !codes.isDisjoint(with: permissions) {
            failure = .noPermission
        } else if chain.contains(where: { $0.domain == NSURLErrorDomain }) {
            failure = .offline
        } else {
            failure = isChecking ? .check : .install
        }
        var details: [String] = []
        for text in chain.map(\.localizedDescription) where !details.contains(text) { details.append(text) }
        return .failed(failure, detail: details.joined(separator: "\n"))
    }

    private static func chain(of error: NSError) -> [NSError] {
        var errors = [error]
        while errors.count < 8, let next = errors.last?.userInfo[NSUnderlyingErrorKey] as? NSError { errors.append(next) }
        return errors
    }
}
#endif
