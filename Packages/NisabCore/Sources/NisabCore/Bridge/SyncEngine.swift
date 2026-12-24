#if os(macOS)
import CloudKit
import Foundation

public struct SyncEngineConfig: Sendable {
    public var cliArguments = ["usage", "--format", "json"]
    public var cliTimeout: TimeInterval = 90
    public var versionArguments = ["--version"]
    public var versionTimeout: TimeInterval = 10
    public var historyInterval: TimeInterval = 55 * 60
    public var historyRetention: TimeInterval = 30 * 24 * 3600
    public var sampleRetention: TimeInterval = 30 * 24 * 3600
    public var samplePruneInterval: TimeInterval = 24 * 3600
    public var macName: String
    public var helperVersion: String
    public var helperBuild: String
    public var cliVersion: String

    public init(macName: String, helperVersion: String, cliVersion: String, helperBuild: String? = nil) {
        self.macName = macName
        self.helperVersion = helperVersion
        self.helperBuild = helperBuild ?? helperVersion
        self.cliVersion = cliVersion
    }
}

public struct CycleFailure: Error, Sendable, Equatable {
    public enum Kind: String, Sendable {
        case timedOut, notFound, exit, noProviders, other
    }

    public let kind: Kind
    public let exitCode: Int32?
    public let message: String

    public init(kind: Kind, exitCode: Int32? = nil, message: String) {
        self.kind = kind
        self.exitCode = exitCode
        self.message = ErrorText.sanitize(message)
    }
}

public enum CycleOutcome: Sendable, Equatable {
    case published
    case skippedBusy
    case failed(CycleFailure)
}

public enum PruneOutcome: Sendable, Equatable {
    case nothingToDelete
    case deleted(Int)
    case failed(String)
}

private struct DecodedUsage {
    let stdout: Data
    let snapshot: Result<UsageSnapshot, CycleFailure>
    let report: CompatibilityReport?
}

public actor SyncEngine {
    private let cli: any CLIRunning
    private let store: any CloudStore
    private let config: SyncEngineConfig
    private let compatibilityStorage: (any CompatibilityStorage)?
    private let now: @Sendable () -> Date
    private var state = WatcherState()
    private var stateLoaded = false
    private var lastSamplePrune: Date?

    public private(set) var isRunning = false
    public private(set) var lastCodexReading = MacSetup.CodexReading.unknown
    public private(set) var lastSnapshot: UsageSnapshot?
    public var hasHealthyReading: Bool { lastSnapshot?.providers.contains { $0.error == nil } ?? false }
    public private(set) var lastError: String?
    public private(set) var lastReport: CompatibilityReport?
    public private(set) var lastVersionError: String?
    public private(set) var lastHeartbeatSaveError: String?

    public init(
        cli: any CLIRunning,
        store: any CloudStore,
        config: SyncEngineConfig,
        compatibilityStorage: (any CompatibilityStorage)? = nil,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.cli = cli
        self.store = store
        self.config = config
        self.compatibilityStorage = compatibilityStorage
        self.now = now
    }

    @discardableResult
    public func runCycle() async -> CycleOutcome {
        if isRunning { return .skippedBusy }
        isRunning = true
        defer { isRunning = false }

        loadStateIfNeeded()
        let (version, versionIsCurrent) = await readVersion()
        let decoded = await fetchUsage(version: version)
        if let report = decoded.report {
            finalize(report: report, stdout: decoded.stdout, version: version, updatesBaseline: versionIsCurrent)
        }
        pruneSamplesIfDue()
        try? compatibilityStorage?.saveState(state)

        switch decoded.snapshot {
        case .success(let snapshot):
            let outcome = await publish(snapshot, version: version)
            lastCodexReading = MacSetupInputs.codexReading(providers: snapshot.providers, published: outcome == .published)
            return outcome
        case .failure(let failure):
            let providers = (try? CodexBarUsageDecoder.decode(decoded.stdout)) ?? []
            lastCodexReading = MacSetupInputs.codexReading(providers: providers, published: false)
            return await fail(failure, version: version)
        }
    }

    @discardableResult
    public func prune() async -> PruneOutcome {
        let cutoff = now().addingTimeInterval(-config.historyRetention)
        do {
            let names = try await store.historyRecordNames(olderThan: cutoff)
            guard !names.isEmpty else { return .nothingToDelete }
            try await store.delete(recordNames: names)
            return .deleted(names.count)
        } catch {
            let message = Self.failure(from: error).message
            lastError = message
            return .failed(message)
        }
    }

    private func publish(_ snapshot: UsageSnapshot, version: String) async -> CycleOutcome {
        let captured = snapshot.generatedAt
        var records = [CloudRecords.record(snapshot)]
        for usage in snapshot.providers where Self.recordsHistory(usage) {
            guard let recent = try? await store.fetchHistory(
                provider: usage.provider,
                newerThan: captured.addingTimeInterval(-config.historyInterval)
            ) else { continue }
            if recent.isEmpty {
                records.append(CloudRecords.record(HistoryPoint(usage, capturedAt: captured)))
            }
        }
        do {
            try await store.save(records)
        } catch {
            return await fail(Self.failure(from: error), version: version)
        }
        lastSnapshot = snapshot
        lastError = nil
        await publishHeartbeat(at: captured, lastError: nil, version: version)
        return .published
    }

    private func fail(_ failure: CycleFailure, version: String) async -> CycleOutcome {
        lastError = failure.message
        await publishHeartbeat(at: now(), lastError: failure.message, version: version)
        return .failed(failure)
    }

    private func fetchUsage(version: String) async -> DecodedUsage {
        let output: CLIOutput
        do {
            output = try await cli.run(arguments: config.cliArguments, timeout: config.cliTimeout)
        } catch {
            return DecodedUsage(stdout: Data(), snapshot: .failure(Self.failure(from: error)), report: nil)
        }
        let captured = now()
        let report = report(for: output, capturedAt: captured, version: version)
        do {
            let snapshot = try makeSnapshot(output, capturedAt: captured, cliVersion: version)
            return DecodedUsage(stdout: output.stdout, snapshot: .success(snapshot), report: report)
        } catch {
            return DecodedUsage(stdout: output.stdout, snapshot: .failure(Self.failure(from: error)), report: report)
        }
    }

    private func makeSnapshot(_ output: CLIOutput, capturedAt captured: Date, cliVersion: String) throws -> UsageSnapshot {
        guard output.exitCode == 0 else {
            let decoded = try? UsageSnapshot(generatedAt: captured, cliVersion: cliVersion, macName: config.macName, usageJSON: output.stdout)
            guard let decoded, decoded.providers.contains(where: { $0.error == nil }) else {
                let firstError = decoded?.providers.lazy.compactMap(\.error).first
                let detail = output.stderr.isEmpty ? firstError ?? "" : output.stderr
                throw CycleFailure(kind: .exit, exitCode: output.exitCode, message: "exit \(output.exitCode): \(detail)")
            }
            return decoded
        }
        let snapshot = try UsageSnapshot(generatedAt: captured, cliVersion: cliVersion, macName: config.macName, usageJSON: output.stdout)
        guard !snapshot.providers.isEmpty else {
            throw CycleFailure(kind: .noProviders, message: HelperError.noProviders.wireText)
        }
        return snapshot
    }

    private static func recordsHistory(_ usage: ProviderUsage) -> Bool {
        guard usage.error == nil else { return false }
        return usage.primary != nil || usage.secondary != nil || !usage.extraRateWindows.isEmpty
    }

    private static func failure(from error: any Error) -> CycleFailure {
        switch error {
        case let failure as CycleFailure: failure
        case CLIRunnerError.timedOut: CycleFailure(kind: .timedOut, message: HelperError.timedOut.wireText)
        case CLIRunnerError.notFound: CycleFailure(kind: .notFound, message: HelperError.codexBarMissing.wireText)
        default: CycleFailure(kind: .other, message: String(describing: error))
        }
    }
}

private extension SyncEngine {
    static let unknownVersion = "unknown"
    static let versionPattern = "^v?[0-9][A-Za-z0-9._+-]*$"

    func loadStateIfNeeded() {
        guard !stateLoaded else { return }
        stateLoaded = true
        state = (try? compatibilityStorage?.loadState()) ?? WatcherState()
    }

    func readVersion() async -> (version: String, isCurrent: Bool) {
        do {
            let output = try await cli.run(arguments: config.versionArguments, timeout: config.versionTimeout)
            let token = (String(bytes: output.stdout, encoding: .utf8) ?? "")
                .split(whereSeparator: \.isWhitespace)
                .lazy
                .map(String.init)
                .first { $0.range(of: Self.versionPattern, options: .regularExpression) != nil }
            guard output.exitCode == 0, let token else {
                let detail = output.exitCode == 0 ? "unreadable output" : "exit \(output.exitCode): \(output.stderr)"
                throw CycleFailure(kind: .other, exitCode: output.exitCode, message: "version \(detail)")
            }
            lastVersionError = nil
            if let known = state.cliVersion, known != token {
                state.previousCliVersion = known
                state.cliUpdatedAt = now()
            }
            state.cliVersion = token
            return (token, true)
        } catch {
            lastVersionError = Self.failure(from: error).message
            return (state.cliVersion ?? config.cliVersion, false)
        }
    }

    func report(for output: CLIOutput, capturedAt captured: Date, version: String) -> CompatibilityReport? {
        let raw = (try? JSONSerialization.jsonObject(with: output.stdout)) as? [Any]
        if output.exitCode != 0, raw == nil { return nil }
        guard let decoded = try? UsageSnapshot(generatedAt: captured, cliVersion: version, macName: config.macName, usageJSON: output.stdout) else {
            return CompatibilityCheck.unreadable()
        }
        guard !decoded.providers.isEmpty else {
            return (raw ?? []).isEmpty ? nil : CompatibilityCheck.unreadable()
        }
        return CompatibilityCheck.evaluate(
            json: decoded.usageJSON,
            providers: decoded.providers,
            cliVersion: version,
            helperBuild: config.helperBuild,
            baseline: state.baseline
        )
    }

    func finalize(report: CompatibilityReport, stdout: Data, version: String, updatesBaseline: Bool) {
        lastReport = report
        state.verdict = report.verdict
        state.issueLines = report.issueLines
        if updatesBaseline, let baseline = report.baseline { state.baseline = baseline }
        guard report.verdict != .ok else { return }
        let name = FileCompatibilityStorage.sampleName(date: now(), cliVersion: version, verdict: report.verdict)
        try? compatibilityStorage?.writeSampleIfAbsent(name: name, json: stdout, notes: sampleNotes(report: report, version: version))
    }

    func sampleNotes(report: CompatibilityReport, version: String) -> String {
        var lines = [
            "# CodexBar sample",
            "",
            "- Version: \(version)",
            "- Previous version: \(state.previousCliVersion ?? "none")",
            "- Verdict: \(report.verdict.rawValue)",
            "",
            "## Issues",
        ]
        lines += report.issues.map { "- \($0.text)" }
        lines += ["", "## New key paths"]
        if report.verdict == .unreadable {
            lines.append("- n/a (output unreadable)")
        } else if report.baseline?.helperBuild != config.helperBuild {
            lines.append("- no baseline")
        } else {
            lines += report.newKeyPaths.isEmpty ? ["- none"] : report.newKeyPaths.map { "- \($0)" }
        }
        lines += ["", "## Baseline"]
        if let baseline = state.baseline {
            lines.append("- Helper build: \(baseline.helperBuild)")
            lines += baseline.providers.map { "- \($0.provider): \($0.cliVersion)" }
        } else {
            lines.append("- none")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    func pruneSamplesIfDue() {
        let current = now()
        if let last = lastSamplePrune, current.timeIntervalSince(last) < config.samplePruneInterval { return }
        lastSamplePrune = current
        try? compatibilityStorage?.pruneSamples(olderThan: current.addingTimeInterval(-config.sampleRetention))
    }

    func publishHeartbeat(at date: Date, lastError: String?, version: String) async {
        let heartbeat = NisabCore.Heartbeat(
            lastSeenAt: date,
            macName: config.macName,
            helperVersion: config.helperVersion,
            lastError: lastError,
            cliVersion: version == Self.unknownVersion ? nil : version,
            previousCliVersion: state.previousCliVersion,
            cliUpdatedAt: state.cliUpdatedAt,
            compatibility: state.verdict,
            compatibilityIssues: state.issueLines
        )
        do {
            try await store.save([CloudRecords.record(heartbeat)])
            lastHeartbeatSaveError = nil
        } catch {
            lastHeartbeatSaveError = Self.failure(from: error).message
        }
    }
}
#endif
