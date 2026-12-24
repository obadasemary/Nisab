import Foundation

public enum ShareSanitizer {
    private static let planMaxLength = 40
    private static let planMaxWords = 5
    private static let modelMaxLength = 64
    private static let modelMaxWords = 3
    private static let providerKeyPattern = "^[a-z0-9][a-z0-9-]{0,23}$"
    private static let pathSegmentPattern = "(^|[/\\\\])(Users|home|private|Volumes|var|tmp)([/\\\\]|$)"
    private static let uuidPattern = "[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}"
    private static let longHexPattern = "[0-9a-f]{24,}"
    private static let drivePattern = "^[A-Za-z]:[/\\\\]"
    private static let allowedLabelPattern = "^[\\p{L}\\p{N}][\\p{L}\\p{N} ._+:/()\\-]*$"
    private static let knownProviders = ["claude": "Claude", "codex": "Codex", "cursor": "Cursor"]
    private static let modelVendors: Set<String> = [
        "openai", "anthropic", "google", "meta-llama", "mistralai", "deepseek", "x-ai", "qwen",
        "cohere", "amazon", "microsoft", "nvidia", "openrouter", "moonshotai", "z-ai", "perplexity"
    ]
    private static let modelFamilies = [
        "claude-", "gpt-", "chatgpt-", "codex-", "o1", "o3", "o4", "gemini-", "gemma-", "grok-",
        "deepseek-", "llama-", "llama", "mistral-", "mixtral-", "codestral-", "devstral-", "magistral-",
        "qwen", "kimi-", "moonshot-", "glm-", "minimax-", "nova-", "command-", "phi-", "sonar-", "composer-"
    ]
    private static let claudeVendorPrefixes = ["anthropic-", "anthropic."]

    public static func plan(_ raw: String?, identities: [Identity] = []) -> String? {
        guard let raw else { return nil }
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty,
              value.count <= planMaxLength,
              wordCount(value) <= planMaxWords,
              !value.contains(where: { "/\\".contains($0) }),
              !names(value, identities),
              safeLabel(value)
        else { return nil }
        return value
    }

    public static func model(_ raw: String, identities: [Identity] = []) -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty,
              value.count <= modelMaxLength,
              wordCount(value) <= modelMaxWords,
              !value.split(separator: "/").contains(where: { $0.range(of: "ft:", options: [.anchored, .caseInsensitive]) != nil }),
              !names(value, identities),
              !value.contains("://"),
              !value.contains("\\"),
              value.filter({ $0 == "/" }).count <= 1,
              safeLabel(value),
              value.contains(where: \.isNumber) || value.contains(where: { "-_./+".contains($0) }),
              isPublicModel(value)
        else { return nil }
        return value
    }

    public static func providerKey(_ id: String) -> String {
        id.range(of: providerKeyPattern, options: .regularExpression) != nil ? id : "other"
    }

    public static func providerName(_ id: String) -> String {
        let key = providerKey(id)
        if let known = knownProviders[key] { return known }
        return key.prefix(1).uppercased() + key.dropFirst()
    }

    private static func isPublicModel(_ value: String) -> Bool {
        let parts = value.lowercased().split(separator: "/", omittingEmptySubsequences: false)
        guard let last = parts.last,
              parts.count == 1 || (parts.count == 2 && modelVendors.contains(String(parts[0])))
        else { return false }
        var name = last
        if let prefix = claudeVendorPrefixes.first(where: { name.hasPrefix($0 + "claude") }) {
            name = name.dropFirst(prefix.count)
        }
        return modelFamilies.contains { family in
            guard name.hasPrefix(family) else { return false }
            if family.hasSuffix("-") { return true }
            guard let next = name.dropFirst(family.count).first else { return true }
            return next.isNumber || "-.:".contains(next)
        }
    }

    private static func safeLabel(_ value: String) -> Bool {
        guard !value.contains("@"),
              value.range(of: drivePattern, options: .regularExpression) == nil,
              !value.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }),
              !value.contains(where: \.isNewline),
              value.range(of: pathSegmentPattern, options: [.regularExpression, .caseInsensitive]) == nil,
              value.range(of: uuidPattern, options: [.regularExpression, .caseInsensitive]) == nil,
              value.range(of: longHexPattern, options: [.regularExpression, .caseInsensitive]) == nil,
              value.range(of: allowedLabelPattern, options: .regularExpression) != nil
        else { return false }
        return true
    }

    private static func wordCount(_ value: String) -> Int {
        value.split(whereSeparator: \.isWhitespace).count
    }

    private static func names(_ value: String, _ identities: [Identity]) -> Bool {
        identities.contains {
            mentions(value, $0.accountEmail)
                || mentions(value, $0.accountEmail?.split(separator: "@").first.map(String.init))
                || mentions(value, $0.accountOrganization)
        }
    }

    static func mentions(_ value: String, _ other: String?) -> Bool {
        guard let other else { return false }
        let needle = tokens(other)
        let haystack = tokens(value)
        guard !needle.isEmpty, needle.count <= haystack.count else { return false }
        return (0...(haystack.count - needle.count)).contains { start in
            Array(haystack[start..<start + needle.count]) == needle
        }
    }

    private static func tokens(_ text: String) -> [Substring] {
        text.lowercased().split(whereSeparator: { $0.isWhitespace || "-_./:@".contains($0) })
    }
}
