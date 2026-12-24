import Foundation
import Observation

@Observable @MainActor
final class BudgetStore {
    static let key = "monthlyBudgetUSD"

    @ObservationIgnored private let defaults: UserDefaults?

    var monthlyBudget: Double? {
        didSet {
            guard let value = monthlyBudget, value > 0, value.isFinite else {
                if monthlyBudget != nil { monthlyBudget = nil }
                defaults?.removeObject(forKey: Self.key)
                return
            }
            defaults?.set(value, forKey: Self.key)
        }
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        let stored = defaults.object(forKey: Self.key) as? Double
        monthlyBudget = stored.flatMap { $0 > 0 && $0.isFinite ? $0 : nil }
    }

    init(monthlyBudget: Double) {
        defaults = nil
        self.monthlyBudget = monthlyBudget
    }
}
