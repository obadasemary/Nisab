import Foundation
import NisabCore
import Observation

@Observable @MainActor
final class SetupProgress {
    private static let key = "setupCompleted"
    private let defaults: UserDefaults
    private(set) var setupCompleted: Bool

    init(defaults: UserDefaults) {
        self.defaults = defaults
        setupCompleted = defaults.bool(forKey: Self.key)
    }

    convenience init(defaults: UserDefaults, cachedSnapshot: UsageSnapshot?, cachedHistory: [String: [HistoryPoint]]) {
        self.init(defaults: defaults)
        recordCompletion(if: Self.hasCompletionEvidence(snapshot: cachedSnapshot, history: cachedHistory))
    }

    static func hasCompletionEvidence(snapshot: UsageSnapshot?, history: [String: [HistoryPoint]]) -> Bool {
        snapshot?.providers.contains { $0.error == nil } == true || history.values.contains { !$0.isEmpty }
    }

    func recordCompletion(if hasEvidence: Bool) {
        guard hasEvidence, !setupCompleted else { return }
        defaults.set(true, forKey: Self.key)
        setupCompleted = true
    }

    func reset() {
        defaults.removeObject(forKey: Self.key)
        setupCompleted = false
    }
}
