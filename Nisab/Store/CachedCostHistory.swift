import Foundation
import NisabCore
import SwiftData

@Model
final class CachedCostHistory {
    @Attribute(.unique) var provider: String
    var capturedAt: Date
    var payload: Data

    init(_ history: CostHistory) throws {
        provider = history.provider
        capturedAt = history.capturedAt
        payload = try history.encoded()
    }

    func update(from history: CostHistory) throws {
        capturedAt = history.capturedAt
        payload = try history.encoded()
    }

    func costHistory() throws -> CostHistory {
        try CostHistory.decode(payload)
    }
}
