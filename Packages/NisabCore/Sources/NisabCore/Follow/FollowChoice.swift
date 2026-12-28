import Foundation

public struct FollowChoice: Codable, Equatable, Sendable {
    public static let maximum = 5
    public static let maximumIdentifierBytes = 64
    public let providers: [String]

    public init(_ providers: [String]) {
        var seen: Set<String> = []
        self.providers = Array(
            providers
                .filter { $0.utf8.count <= Self.maximumIdentifierBytes && seen.insert($0).inserted }
                .prefix(Self.maximum)
        )
    }

    private enum CodingKeys: String, CodingKey {
        case providers
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(try container.decode([String].self, forKey: .providers))
    }
}
