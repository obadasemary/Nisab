import Foundation

public struct CostHistory: Sendable, Codable, Equatable {
    public static let currentSchemaVersion = 1

    public let schemaVersion: Int
    public let provider: String
    public let capturedAt: Date
    public let timeZoneIdentifier: String
    public let cost: ProviderCost

    public init(cost: ProviderCost, capturedAt: Date, timeZone: TimeZone) {
        schemaVersion = Self.currentSchemaVersion
        provider = cost.provider
        self.capturedAt = capturedAt
        timeZoneIdentifier = timeZone.identifier
        self.cost = cost
    }

    public var calendar: CostCalendar {
        CostCalendar(timeZone: TimeZone(identifier: timeZoneIdentifier) ?? TimeZone(identifier: "UTC") ?? .gmt)
    }

    public var isUSD: Bool {
        (cost.currencyCode ?? "USD") == "USD"
    }

    public var anchorDay: String {
        calendar.dayKey(for: cost.updatedAt ?? capturedAt)
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }

    public static func decode(_ data: Data) throws -> CostHistory {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(CostHistory.self, from: data)
    }
}
