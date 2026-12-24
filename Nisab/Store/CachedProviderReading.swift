import Foundation
import NisabCore
import SwiftData

struct ProviderReading: Equatable {
    let usage: ProviderUsage
    let observedAt: Date
}

@Model
final class CachedProviderReading {
    @Attribute(.unique) var provider: String
    var usageJSON: Data
    var observedAt: Date

    init(_ reading: ProviderReading) throws {
        provider = reading.usage.provider
        usageJSON = try JSONEncoder().encode(reading.usage)
        observedAt = reading.observedAt
    }

    func reading() throws -> ProviderReading {
        ProviderReading(usage: try JSONDecoder().decode(ProviderUsage.self, from: usageJSON), observedAt: observedAt)
    }
}
