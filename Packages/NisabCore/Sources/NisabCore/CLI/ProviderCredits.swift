import Foundation

public struct ProviderCredits: Sendable, Equatable {
    public struct Balance: Sendable, Equatable {
        public let remaining: Double
        public let creditsAvailable: Bool
    }

    public struct ExtraUsage: Sendable, Equatable {
        public let used: Double
        public let limit: Double
        public let balance: Double?
        public let currencyCode: String?
        public let period: String?
    }

    public let resetCredits: ResetCredits?
    public let balance: Balance?
    public let extraUsage: ExtraUsage?
}

public enum ProviderCreditsDecoder {
    public static func decode(_ usageJSON: Data) -> [String: ProviderCredits] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let elements = try? decoder.decode([Element].self, from: usageJSON) else { return [:] }
        var result: [String: ProviderCredits] = [:]
        for element in elements {
            guard let provider = element.provider, result[provider] == nil else { continue }
            result[provider] = element.credits
        }
        return result
    }
}

private struct Element: Decodable {
    let provider: String?
    let credits: ProviderCredits

    private enum RootKeys: String, CodingKey {
        case provider, resetCredits, credits, usage
    }

    private enum UsageKeys: String, CodingKey {
        case providerCost
    }

    init(from decoder: any Decoder) {
        let root = try? decoder.container(keyedBy: RootKeys.self)
        provider = root.flatMap { try? $0.decode(String.self, forKey: .provider) }
        let resetCredits = root.flatMap { try? $0.decodeIfPresent(ResetCredits.self, forKey: .resetCredits) }
        let balance = root.flatMap { try? $0.decodeIfPresent(BalancePayload.self, forKey: .credits) }
        let cost = root
            .flatMap { try? $0.nestedContainer(keyedBy: UsageKeys.self, forKey: .usage) }
            .flatMap { try? $0.decodeIfPresent(CostPayload.self, forKey: .providerCost) }
        credits = ProviderCredits(
            resetCredits: resetCredits ?? nil,
            balance: (balance ?? nil)?.balance,
            extraUsage: (cost ?? nil)?.extraUsage
        )
    }
}

private struct BalancePayload: Decodable {
    let remaining: Double?
    let creditsAvailable: Bool?
    let balanceReadSucceeded: Bool?

    var balance: ProviderCredits.Balance? {
        guard let remaining, balanceReadSucceeded != false else { return nil }
        return ProviderCredits.Balance(remaining: remaining, creditsAvailable: creditsAvailable ?? false)
    }
}

private struct CostPayload: Decodable {
    let used: Double?
    let limit: Double?
    let balance: Double?
    let currencyCode: String?
    let period: String?

    var extraUsage: ProviderCredits.ExtraUsage? {
        guard let used else { return nil }
        return ProviderCredits.ExtraUsage(
            used: used, limit: limit ?? 0, balance: balance, currencyCode: currencyCode, period: period
        )
    }
}
