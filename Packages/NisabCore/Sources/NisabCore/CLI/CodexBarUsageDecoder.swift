import Foundation
import os

public enum CodexBarUsageDecoder {
    static let logger = Logger(subsystem: "com.SamuraiStudios.NisabCore", category: "decoder")

    public static func decode(_ data: Data) throws -> [ProviderUsage] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([Element].self, from: data).compactMap(\.usage)
    }

    static func failureSummary(_ error: any Error) -> (kind: String, path: String) {
        guard let error = error as? DecodingError else { return ("other", "") }
        switch error {
        case .typeMismatch(_, let context): return ("typeMismatch", path(context.codingPath))
        case .valueNotFound(_, let context): return ("valueNotFound", path(context.codingPath))
        case .keyNotFound(let key, let context): return ("keyNotFound", path(context.codingPath + [key]))
        case .dataCorrupted(let context): return ("dataCorrupted", path(context.codingPath))
        @unknown default: return ("unknown", "")
        }
    }

    private static func path(_ keys: [any CodingKey]) -> String {
        keys.map { key in key.intValue.map { "[\($0)]" } ?? key.stringValue }.joined(separator: ".")
    }
}

private struct Element: Decodable {
    let usage: ProviderUsage?

    private enum ProviderKey: String, CodingKey {
        case provider
    }

    init(from decoder: any Decoder) {
        let provider = (try? decoder.container(keyedBy: ProviderKey.self))
            .flatMap { try? $0.decode(String.self, forKey: .provider) }
        do {
            usage = try ProviderUsage(from: decoder)
        } catch {
            let summary = CodexBarUsageDecoder.failureSummary(error)
            CodexBarUsageDecoder.logger.error(
                "Provider \(provider ?? "<none>", privacy: .public) failed to decode: \(summary.kind, privacy: .public) at \(summary.path, privacy: .public)"
            )
            let message = ProviderUsage.reportedError(from: decoder) ?? ProviderUsage.unreadableMessage
            usage = provider.map { ProviderUsage.errorCard(provider: $0, message: message) }
        }
    }
}
