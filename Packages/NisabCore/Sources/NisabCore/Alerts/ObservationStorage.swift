import Foundation

public protocol ObservationStorage: Sendable {
    func load() throws -> [String: SessionObservation]?
    func save(_ observations: [String: SessionObservation]) throws
}

public struct FileObservationStorage: ObservationStorage {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public func load() throws -> [String: SessionObservation]? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([String: SessionObservation].self, from: Data(contentsOf: url))
    }

    public func save(_ observations: [String: SessionObservation]) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(observations)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }
}
