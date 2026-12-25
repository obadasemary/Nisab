import Foundation

public struct SnapshotFileStore: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public var exists: Bool { FileManager.default.fileExists(atPath: url.path) }

    public func load() -> UsageSnapshot? {
        guard let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(StoredSnapshot.self, from: data),
              file.formatVersion == 1 else { return nil }
        return try? UsageSnapshot(generatedAt: file.generatedAt, cliVersion: file.cliVersion, macName: file.macName, usageJSON: file.usageJSON)
    }

    public func save(_ snapshot: UsageSnapshot) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(StoredSnapshot(snapshot: snapshot))
        #if os(iOS)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try data.write(to: url, options: .atomic)
        #endif
    }

    public func delete() throws {
        do {
            try FileManager.default.removeItem(at: url)
        } catch CocoaError.fileNoSuchFile {
            return
        }
    }
}

private struct StoredSnapshot: Codable {
    let formatVersion: Int
    let generatedAt: Date
    let cliVersion: String
    let macName: String
    let usageJSON: Data

    init(snapshot: UsageSnapshot) {
        formatVersion = 1
        generatedAt = snapshot.generatedAt
        cliVersion = snapshot.cliVersion
        macName = snapshot.macName
        usageJSON = snapshot.usageJSON
    }
}
