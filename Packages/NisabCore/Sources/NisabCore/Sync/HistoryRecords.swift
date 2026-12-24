import CloudKit
import Foundation

extension HistoryPoint {
    public init(
        provider: String,
        capturedAt: Date,
        sessionUsed: Double?,
        weeklyUsed: Double?,
        extraUsed: [Double] = [],
        sessionResetsAt: Date? = nil,
        weeklyResetsAt: Date? = nil,
        paceDelta: Int? = nil
    ) {
        self.capturedAt = capturedAt
        self.provider = provider
        self.sessionUsed = sessionUsed
        self.weeklyUsed = weeklyUsed
        self.extraUsed = extraUsed
        self.sessionResetsAt = sessionResetsAt
        self.weeklyResetsAt = weeklyResetsAt
        self.paceDelta = paceDelta
    }
}

extension HistoryPoint: Codable {
    private enum CodingKeys: String, CodingKey {
        case capturedAt, provider, sessionUsed, weeklyUsed, extraUsed, sessionResetsAt, weeklyResetsAt, paceDelta
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            provider: try c.decode(String.self, forKey: .provider),
            capturedAt: try c.decode(Date.self, forKey: .capturedAt),
            sessionUsed: try c.decodeIfPresent(Double.self, forKey: .sessionUsed),
            weeklyUsed: try c.decodeIfPresent(Double.self, forKey: .weeklyUsed),
            extraUsed: try c.decodeIfPresent([Double].self, forKey: .extraUsed) ?? [],
            sessionResetsAt: try c.decodeIfPresent(Date.self, forKey: .sessionResetsAt),
            weeklyResetsAt: try c.decodeIfPresent(Date.self, forKey: .weeklyResetsAt),
            paceDelta: try c.decodeIfPresent(Int.self, forKey: .paceDelta)
        )
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(capturedAt, forKey: .capturedAt)
        try c.encode(provider, forKey: .provider)
        try c.encodeIfPresent(sessionUsed, forKey: .sessionUsed)
        try c.encodeIfPresent(weeklyUsed, forKey: .weeklyUsed)
        try c.encode(extraUsed, forKey: .extraUsed)
        try c.encodeIfPresent(sessionResetsAt, forKey: .sessionResetsAt)
        try c.encodeIfPresent(weeklyResetsAt, forKey: .weeklyResetsAt)
        try c.encodeIfPresent(paceDelta, forKey: .paceDelta)
    }
}

extension CloudRecords {
    public static func historyPoint(from r: CKRecord) throws -> HistoryPoint {
        guard let capturedAt = r["capturedAt"] as? Date else { throw CloudRecordError.missingField("capturedAt") }
        guard let provider = r["provider"] as? String else { throw CloudRecordError.missingField("provider") }
        return HistoryPoint(
            provider: provider,
            capturedAt: capturedAt,
            sessionUsed: r["sessionUsed"] as? Double,
            weeklyUsed: r["weeklyUsed"] as? Double,
            extraUsed: r["extraUsed"] as? [Double] ?? [],
            sessionResetsAt: r["sessionResetsAt"] as? Date,
            weeklyResetsAt: r["weeklyResetsAt"] as? Date,
            paceDelta: r["paceDelta"] as? Int
        )
    }
}
