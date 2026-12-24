import Foundation
import Testing
@testable import Nisab

@MainActor
@Suite struct BudgetStoreTests {
    private func makeDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: UUID().uuidString))
    }

    @Test func roundTripsThroughDefaults() throws {
        let defaults = try makeDefaults()
        BudgetStore(defaults: defaults).monthlyBudget = 500
        #expect(BudgetStore(defaults: defaults).monthlyBudget == 500)
    }

    @Test(arguments: [0, -1, Double.infinity, Double.nan])
    func zeroNegativeOrNonFiniteClears(value: Double) throws {
        let defaults = try makeDefaults()
        let store = BudgetStore(defaults: defaults)
        store.monthlyBudget = 500
        store.monthlyBudget = value
        #expect(store.monthlyBudget == nil)
        #expect(defaults.object(forKey: BudgetStore.key) == nil)
    }

    @Test func nilClears() throws {
        let defaults = try makeDefaults()
        let store = BudgetStore(defaults: defaults)
        store.monthlyBudget = 500
        store.monthlyBudget = nil
        #expect(store.monthlyBudget == nil)
        #expect(defaults.object(forKey: BudgetStore.key) == nil)
    }
}
