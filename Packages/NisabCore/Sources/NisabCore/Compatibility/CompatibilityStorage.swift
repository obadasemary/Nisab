import Foundation

public struct WatcherState: Sendable, Codable, Equatable {
    public var baseline: UsageShape?
    public var cliVersion: String?
    public var previousCliVersion: String?
    public var cliUpdatedAt: Date?
    public var verdict: CompatibilityVerdict?
    public var issueLines: [String]

    public init(
        baseline: UsageShape? = nil,
        cliVersion: String? = nil,
        previousCliVersion: String? = nil,
        cliUpdatedAt: Date? = nil,
        verdict: CompatibilityVerdict? = nil,
        issueLines: [String] = []
    ) {
        self.baseline = baseline
        self.cliVersion = cliVersion
        self.previousCliVersion = previousCliVersion
        self.cliUpdatedAt = cliUpdatedAt
        self.verdict = verdict
        self.issueLines = issueLines
    }
}

public protocol CompatibilityStorage: Sendable {
    func loadState() throws -> WatcherState?
    func saveState(_ state: WatcherState) throws
    func writeSampleIfAbsent(name: String, json: Data, notes: String) throws
    func pruneSamples(olderThan cutoff: Date) throws
}

#if os(macOS)
public struct FileCompatibilityStorage: CompatibilityStorage {
    private let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    private var stateURL: URL { directory.appendingPathComponent("watcher-state.json") }
    private var samplesURL: URL { directory.appendingPathComponent("codexbar-samples", isDirectory: true) }

    public func loadState() throws -> WatcherState? {
        guard FileManager.default.fileExists(atPath: stateURL.path) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(WatcherState.self, from: Data(contentsOf: stateURL))
    }

    public func saveState(_ state: WatcherState) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(state).write(to: stateURL, options: .atomic)
    }

    public func writeSampleIfAbsent(name: String, json: Data, notes: String) throws {
        let jsonURL = samplesURL.appendingPathComponent("\(name).json")
        guard !FileManager.default.fileExists(atPath: jsonURL.path) else { return }
        try FileManager.default.createDirectory(at: samplesURL, withIntermediateDirectories: true)
        try Data(notes.utf8).write(to: samplesURL.appendingPathComponent("\(name).md"), options: .atomic)
        try json.write(to: jsonURL, options: .atomic)
    }

    public func pruneSamples(olderThan cutoff: Date) throws {
        guard FileManager.default.fileExists(atPath: samplesURL.path) else { return }
        let files = try FileManager.default.contentsOfDirectory(
            at: samplesURL,
            includingPropertiesForKeys: [.contentModificationDateKey]
        )
        for file in files where ["json", "md"].contains(file.pathExtension) {
            let modified = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            if let modified, modified < cutoff {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    public static func sampleName(date: Date, cliVersion: String, verdict: CompatibilityVerdict) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd"
        return "usage-\(formatter.string(from: date))-v\(cliVersion)-\(verdict.rawValue)"
    }
}
#endif
