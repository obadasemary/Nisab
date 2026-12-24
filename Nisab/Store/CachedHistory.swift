import Foundation
import NisabCore
import SwiftData

@Model
final class CachedHistory {
    @Attribute(.unique) var provider: String
    var coveredFrom: Date
    var payload: Data

    init(provider: String, coveredFrom: Date, points: [HistoryPoint]) throws {
        self.provider = provider
        self.coveredFrom = coveredFrom
        payload = try JSONEncoder().encode(points)
    }

    func update(coveredFrom: Date, points: [HistoryPoint]) throws {
        payload = try JSONEncoder().encode(points)
        self.coveredFrom = coveredFrom
    }

    func points() throws -> [HistoryPoint] {
        try JSONDecoder().decode([HistoryPoint].self, from: payload)
    }
}
