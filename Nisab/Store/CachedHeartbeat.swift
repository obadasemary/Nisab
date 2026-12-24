import Foundation
import NisabCore
import SwiftData

@Model
final class CachedHeartbeat {
    static let latestID = "latest"

    @Attribute(.unique) var id: String
    var lastSeenAt: Date
    var macName: String
    var helperVersion: String
    var lastError: String?
    var cliVersion: String?
    var previousCliVersion: String?
    var cliUpdatedAt: Date?
    var compatibility: String?
    var compatibilityIssues: [String]?

    init(_ heartbeat: Heartbeat) {
        id = Self.latestID
        lastSeenAt = heartbeat.lastSeenAt
        macName = heartbeat.macName
        helperVersion = heartbeat.helperVersion
        lastError = heartbeat.lastError
        cliVersion = heartbeat.cliVersion
        previousCliVersion = heartbeat.previousCliVersion
        cliUpdatedAt = heartbeat.cliUpdatedAt
        compatibility = heartbeat.compatibility?.rawValue
        compatibilityIssues = heartbeat.compatibilityIssues
    }

    func update(from heartbeat: Heartbeat) {
        lastSeenAt = heartbeat.lastSeenAt
        macName = heartbeat.macName
        helperVersion = heartbeat.helperVersion
        lastError = heartbeat.lastError
        cliVersion = heartbeat.cliVersion
        previousCliVersion = heartbeat.previousCliVersion
        cliUpdatedAt = heartbeat.cliUpdatedAt
        compatibility = heartbeat.compatibility?.rawValue
        compatibilityIssues = heartbeat.compatibilityIssues
    }

    var heartbeat: Heartbeat {
        Heartbeat(
            lastSeenAt: lastSeenAt,
            macName: macName,
            helperVersion: helperVersion,
            lastError: lastError,
            cliVersion: cliVersion,
            previousCliVersion: previousCliVersion,
            cliUpdatedAt: cliUpdatedAt,
            compatibility: compatibility.flatMap(CompatibilityVerdict.init(rawValue:)),
            compatibilityIssues: compatibilityIssues ?? []
        )
    }
}
