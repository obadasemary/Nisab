import NisabCore
import SwiftUI

struct BudgetField: View {
    let budget: BudgetStore

    @State private var text = ""
    @FocusState private var isFocused: Bool

    private let format = BudgetFormat()

    var body: some View {
        TextField("Monthly budget", text: $text)
            .keyboardType(.decimalPad)
            .focused($isFocused)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { isFocused = false }
                }
            }
            .onChange(of: isFocused) {
                text = isFocused ? format.editText(budget.monthlyBudget) : format.shownText(budget.monthlyBudget)
            }
            .onChange(of: text) {
                guard isFocused else { return }
                budget.monthlyBudget = format.amount(typed: text, keeping: budget.monthlyBudget)
            }
            .onChange(of: budget.monthlyBudget, initial: true) {
                guard !isFocused else { return }
                text = format.shownText(budget.monthlyBudget)
            }
    }
}
