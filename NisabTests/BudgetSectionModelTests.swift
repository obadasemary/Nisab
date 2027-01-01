import NisabCore
import Testing
@testable import Nisab

@Suite struct BudgetSectionModelTests {
    private func spend(spent: Double, projected: Double?, through: String? = "2026-11-20") -> MonthlySpend {
        MonthlySpend(monthKey: "2026-11", spent: spent, dataThroughDay: through, dayOfMonth: 20, daysInMonth: 30, projected: projected, isEmpty: false)
    }

    @Test(.comparesWithEnglish) func underBudgetCopy() {
        let model = BudgetSectionModel(spend: spend(spent: 312.40, projected: 468.60), budget: 500)
        #expect(model.headline == "$312.40 of $500.00")
        #expect(model.detail == "62% used · on track for $468.60 · data through Nov\u{A0}20")
        #expect(model.level == .under)
    }

    @Test(.comparesWithEnglish) func projectedOverCopy() {
        let model = BudgetSectionModel(spend: spend(spent: 400, projected: 600), budget: 500)
        #expect(model.level == .projectedOver)
        #expect(model.detail.contains("on track for $600.00"))
    }

    @Test(.comparesWithEnglish) func overBudgetCopy() {
        let model = BudgetSectionModel(spend: spend(spent: 512.40, projected: 700), budget: 500)
        #expect(model.detail == "$12.40 over budget · data through Nov\u{A0}20")
        #expect(model.fraction == 1)
        #expect(model.level == .over)
    }

    @Test(.comparesWithEnglish) func noProjectionCopy() {
        let model = BudgetSectionModel(spend: spend(spent: 100, projected: nil), budget: 500)
        #expect(model.detail == "20% used · data through Nov\u{A0}20")
        #expect(!model.detail.contains("on track"))
    }

    @Test(.comparesWithEnglish) func noDataThroughDayCopy() {
        let model = BudgetSectionModel(spend: spend(spent: 100, projected: 150, through: nil), budget: 500)
        #expect(model.detail == "20% used · on track for $150.00")
    }

    @Test(.comparesWithEnglish) func accessibilityLabelJoinsHeadlineAndDetail() {
        let model = BudgetSectionModel(spend: spend(spent: 100, projected: nil), budget: 500)
        #expect(model.accessibilityLabel == "Monthly budget, \(model.headline), \(model.detail)")
    }
}
