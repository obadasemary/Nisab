import Foundation
import os

public enum CodexBarCostDecoder {
    static let logger = Logger(subsystem: "com.SamuraiStudios.NisabCore", category: "cost-decoder")

    public static func decode(_ data: Data) throws -> [ProviderCost] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([Element].self, from: data).compactMap(\.cost)
    }
}

private struct Element: Decodable {
    let cost: ProviderCost?

    private enum ProviderKey: String, CodingKey {
        case provider
    }

    init(from decoder: any Decoder) {
        let provider = (try? decoder.container(keyedBy: ProviderKey.self))
            .flatMap { try? $0.decode(String.self, forKey: .provider) }
        do {
            cost = try ProviderCost(from: decoder)
        } catch {
            let summary = CodexBarUsageDecoder.failureSummary(error)
            CodexBarCostDecoder.logger.error(
                "Provider \(provider ?? "<none>", privacy: .public) failed to decode: \(summary.kind, privacy: .public) at \(summary.path, privacy: .public)"
            )
            cost = provider.map { ProviderCost(provider: $0, error: ProviderCost.unreadableMessage) }
        }
    }
}
