#if os(macOS)
import CloudKit
import Foundation
import os

public struct CostSyncConfig: Sendable {
    public var cliArguments = ["cost", "--format", "json", "--days", "365"]
    public var cliTimeout: TimeInterval = 300
    public var timeZone: @Sendable () -> TimeZone = { CostBucketTimeZone.current() }
    public var assetDirectory: URL = FileManager.default.temporaryDirectory.appending(path: "NisabCost", directoryHint: .isDirectory)

    public init() {}
}

public enum CostCycleOutcome: Sendable, Equatable {
    case published([String])
    case skippedBusy
    case failed(CycleFailure)
}

public struct SkippedProvider: Sendable, Equatable {
    public let provider: String
    public let reason: String

    public init(provider: String, reason: String) {
        self.provider = provider
        self.reason = ErrorText.sanitize(reason)
    }
}

public actor CostSyncEngine {
    private static let logger = Logger(subsystem: "com.SamuraiStudios.NisabCore", category: "cost-sync")

    private let cli: any CLIRunning
    private let store: any CloudStore
    private let config: CostSyncConfig
    private let now: @Sendable () -> Date

    public private(set) var isRunning = false
    public private(set) var lastPublishedAt: Date?
    public private(set) var lastError: String?
    public private(set) var lastSkipped: [SkippedProvider] = []

    public init(cli: any CLIRunning, store: any CloudStore, config: CostSyncConfig = .init(), now: @escaping @Sendable () -> Date = Date.init) {
        self.cli = cli
        self.store = store
        self.config = config
        self.now = now
    }

    @discardableResult
    public func runCycle() async -> CostCycleOutcome {
        if isRunning { return .skippedBusy }
        isRunning = true
        defer { isRunning = false }
        lastSkipped = []

        var assetURLs: [URL] = []
        defer {
            for url in assetURLs { try? FileManager.default.removeItem(at: url) }
        }

        do {
            let zone = config.timeZone()
            let output = try await cli.run(arguments: config.cliArguments, timeout: config.cliTimeout)
            guard config.timeZone().identifier == zone.identifier else {
                throw CycleFailure(kind: .other, message: "Cost bucket time zone changed during the run")
            }
            let captured = now()
            let decoded = try Self.publishable(output)
            var seen = Set<String>()
            let publishable = decoded.filter { $0.error == nil && seen.insert($0.provider).inserted }
            for cost in decoded {
                guard let reason = cost.error, seen.insert(cost.provider).inserted else { continue }
                lastSkipped.append(SkippedProvider(provider: cost.provider, reason: reason))
            }
            guard !publishable.isEmpty else { throw Self.noPublishableFailure(output, skipped: lastSkipped.map(\.provider)) }

            var records: [CKRecord] = []
            for cost in publishable {
                let history = CostHistory(cost: cost, capturedAt: captured, timeZone: zone)
                let url = try CloudRecords.writeCostAsset(history, in: config.assetDirectory)
                assetURLs.append(url)
                records.append(CloudRecords.record(history, assetURL: url))
            }
            try await store.save(records)
            lastPublishedAt = captured
            lastError = nil
            return .published(publishable.map(\.provider))
        } catch {
            let failure = Self.failure(from: error)
            lastError = failure.message
            Self.logger.error("Cost cycle failed: \(failure.kind.rawValue, privacy: .public)")
            return .failed(failure)
        }
    }

    private static func publishable(_ output: CLIOutput) throws -> [ProviderCost] {
        do {
            return try CodexBarCostDecoder.decode(output.stdout)
        } catch {
            if output.exitCode != 0 {
                throw CycleFailure(kind: .exit, exitCode: output.exitCode, message: "exit \(output.exitCode): \(output.stderr)")
            }
            throw CycleFailure(kind: .other, message: "Cost output could not be read")
        }
    }

    private static func noPublishableFailure(_ output: CLIOutput, skipped: [String]) -> CycleFailure {
        guard output.exitCode != 0 else {
            guard !skipped.isEmpty else {
                return CycleFailure(kind: .noProviders, message: HelperError.noProviders.wireText)
            }
            return CycleFailure(kind: .noProviders, message: "Every provider reported an error: \(skipped.joined(separator: ", "))")
        }
        let firstError = (try? CodexBarCostDecoder.decode(output.stdout))?.lazy.compactMap(\.error).first
        let detail = output.stderr.isEmpty ? firstError ?? "" : output.stderr
        return CycleFailure(kind: .exit, exitCode: output.exitCode, message: "exit \(output.exitCode): \(detail)")
    }

    private static func failure(from error: any Error) -> CycleFailure {
        switch error {
        case let failure as CycleFailure: failure
        case CLIRunnerError.timedOut: CycleFailure(kind: .timedOut, message: HelperError.timedOut.wireText)
        case CLIRunnerError.notFound: CycleFailure(kind: .notFound, message: HelperError.codexBarMissing.wireText)
        default: CycleFailure(kind: .other, message: ErrorText.describe(error))
        }
    }
}
#endif
