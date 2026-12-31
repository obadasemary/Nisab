public struct FollowLook: Codable, Hashable, Sendable {
    public enum Shows: String, Codable, CaseIterable, Sendable { case both, session, week }
    public enum Compact: String, Codable, CaseIterable, Sendable { case numbers, rings }
    public enum BesideOne: String, Codable, CaseIterable, Sendable { case resetTimer, nothing }
    public enum Layout: String, Codable, CaseIterable, Sendable { case automatic, columns }

    public var shows: Shows
    public var compact: Compact
    public var besideOne: BesideOne
    public var layout: Layout

    public init(shows: Shows = .both, compact: Compact = .numbers, besideOne: BesideOne = .resetTimer, layout: Layout = .automatic) {
        self.shows = shows
        self.compact = compact
        self.besideOne = besideOne
        self.layout = layout
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func value<Value: Decodable>(_ key: CodingKeys, or standard: Value) -> Value {
            (try? container.decode(Value.self, forKey: key)) ?? standard
        }
        self.init(
            shows: value(.shows, or: .both), compact: value(.compact, or: .numbers),
            besideOne: value(.besideOne, or: .resetTimer), layout: value(.layout, or: .automatic)
        )
    }
}
