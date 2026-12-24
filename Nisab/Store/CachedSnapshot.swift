import Foundation
import NisabCore
import SwiftData

@Model
final class CachedSnapshot {
    static let latestID = "latest"

    @Attribute(.unique) var id: String
    var generatedAt: Date
    var cliVersion: String
    var macName: String
    var usageJSON: Data

    init(_ snapshot: UsageSnapshot) {
        id = Self.latestID
        generatedAt = snapshot.generatedAt
        cliVersion = snapshot.cliVersion
        macName = snapshot.macName
        usageJSON = snapshot.usageJSON
    }

    func update(from snapshot: UsageSnapshot) {
        generatedAt = snapshot.generatedAt
        cliVersion = snapshot.cliVersion
        macName = snapshot.macName
        usageJSON = snapshot.usageJSON
    }

    func usageSnapshot() throws -> UsageSnapshot {
        try UsageSnapshot(generatedAt: generatedAt, cliVersion: cliVersion, macName: macName, usageJSON: usageJSON)
    }
}
