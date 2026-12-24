import Foundation

struct MatchedProvider {
    let raw: [String: Any]
    let usage: ProviderUsage
}

enum CompatibilityRules {
    static let unknownProvider = "?"
    static let unknownVersion = "unknown"
    static let maxIssueLines = 5
    static let maxNewKeyPaths = 50
    static let maxKeyPathDepth = 4

    static func match(raw: [Any], providers: [ProviderUsage]) -> (issues: [CompatibilityIssue], pairs: [MatchedProvider]) {
        var remaining = providers[...]
        var issues: [CompatibilityIssue] = []
        var pairs: [MatchedProvider] = []
        for element in raw {
            guard let object = element as? [String: Any], object["provider"] is String else {
                issues.append(.droppedItems(provider: unknownProvider, item: .providerEntry, count: 1))
                continue
            }
            guard let usage = remaining.popFirst() else { continue }
            pairs.append(MatchedProvider(raw: object, usage: usage))
            issues += readIssues(raw: object, usage: usage)
        }
        return (issues, pairs)
    }

    static func readIssues(raw: [String: Any], usage: ProviderUsage) -> [CompatibilityIssue] {
        if usage.error == ProviderUsage.unreadableMessage {
            return [.unreadableProvider(usage.provider)]
        }
        guard usage.error == nil else { return [] }
        return droppedCounts(raw: raw, usage: usage)
            .filter { $0.count > 0 }
            .map { .droppedItems(provider: usage.provider, item: $0.item, count: $0.count) }
    }

    static func droppedCounts(raw: [String: Any], usage: ProviderUsage) -> [(item: DroppedItem, count: Int)] {
        let rawUsage = raw["usage"] as? [String: Any] ?? [:]
        let windows = count(rawUsage["extraRateWindows"]) - usage.extraRateWindows.count
        let rawSections = rawUsage["details"] as? [Any] ?? []
        let sections = rawSections.count - usage.details.count
        var rows = 0
        if sections == 0 {
            let rawRows = rawSections.reduce(0) { $0 + count(($1 as? [String: Any])?["rows"]) }
            rows = rawRows - usage.details.reduce(0) { $0 + $1.rows.count }
        }
        return [(.extraWindow, windows), (.detailSection, sections), (.detailRow, rows)]
    }

    private static func count(_ value: Any?) -> Int {
        (value as? [Any])?.count ?? 0
    }

    static func lostIssues(providers: [ProviderUsage], cliVersion: String, helperBuild: String, baseline: UsageShape?) -> [CompatibilityIssue] {
        guard let baseline, baseline.helperBuild == helperBuild, cliVersion != unknownVersion else { return [] }
        return baseline.providers.flatMap { entry -> [CompatibilityIssue] in
            guard entry.cliVersion != cliVersion, entry.cliVersion != unknownVersion else { return [] }
            return lostItems(entry: entry, current: providers.first { $0.provider == entry.provider })
                .map { .lostSinceUpdate(provider: entry.provider, item: $0, version: cliVersion) }
        }
    }

    static func lostItems(entry: ProviderShape, current: ProviderUsage?) -> [LostItem] {
        guard let current else { return [.provider] }
        guard current.error == nil else { return [] }
        var items: [LostItem] = []
        if entry.hasPrimary, current.primary == nil { items.append(.sessionLimit) }
        if entry.hasSecondary, current.secondary == nil { items.append(.weeklyLimit) }
        return items
    }

    static func mergedBaseline(matched: [MatchedProvider], cliVersion: String, helperBuild: String, baseline: UsageShape?) -> UsageShape {
        let carried = baseline?.helperBuild == helperBuild ? baseline : nil
        var seen = Set<String>()
        var entries: [ProviderShape] = []
        var kept: [String] = []
        for pair in matched where seen.insert(pair.usage.provider).inserted {
            let usage = pair.usage
            if usage.error == nil {
                entries.append(ProviderShape(provider: usage.provider, cliVersion: cliVersion, hasPrimary: usage.primary != nil, hasSecondary: usage.secondary != nil))
            } else if let previous = carried?.providers.first(where: { $0.provider == usage.provider }) {
                entries.append(previous)
                kept.append(usage.provider)
            }
        }
        let currentPaths = keyPaths(of: matched.filter { $0.usage.error == nil })
        let keptPaths = (carried?.keyPaths ?? []).filter { path in kept.contains { path.hasPrefix("\($0).") } }
        return UsageShape(helperBuild: helperBuild, providers: entries, keyPaths: Array(currentPaths.union(keptPaths)).sorted())
    }

    static func newKeyPaths(matched: [MatchedProvider], helperBuild: String, baseline: UsageShape?) -> [String] {
        guard let baseline, baseline.helperBuild == helperBuild else { return [] }
        let readable = matched.filter { $0.usage.error == nil || $0.usage.error == ProviderUsage.unreadableMessage }
        let added = keyPaths(of: readable).subtracting(baseline.keyPaths)
        return Array(added.sorted().prefix(maxNewKeyPaths))
    }

    static func keyPaths(of matched: [MatchedProvider]) -> Set<String> {
        var paths = Set<String>()
        for pair in matched {
            for (key, value) in pair.raw {
                collect(value, path: "\(pair.usage.provider).\(key)", depth: 1, into: &paths)
            }
        }
        return paths
    }

    private static func collect(_ value: Any, path: String, depth: Int, into paths: inout Set<String>) {
        if let array = value as? [Any] {
            paths.insert("\(path)[]")
            for item in array {
                collect(item, path: "\(path)[]", depth: depth, into: &paths)
            }
            return
        }
        paths.insert(path)
        guard depth < maxKeyPathDepth, let object = value as? [String: Any] else { return }
        for (key, child) in object {
            collect(child, path: "\(path).\(key)", depth: depth + 1, into: &paths)
        }
    }
}
