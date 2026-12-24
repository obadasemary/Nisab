import NisabCore
import SwiftUI

struct CostPickers: View {
    @Bindable var preferences: CostPreferences
    var histories: [CostHistory] = []

    private var selection: Binding<CostRange> {
        Binding(get: { preferences.range.effective(histories: histories) }, set: { preferences.range = $0 })
    }

    var body: some View {
        VStack(spacing: 10) {
            Picker("History range", selection: selection) {
                ForEach(CostRange.available(histories: histories), id: \.self) { range in
                    Text(range.label()).tag(range)
                }
            }
            .accessibilityLabel("History range")
            Picker("Usage measure", selection: $preferences.measure) {
                Text(String(localized: "cost.measure.cost", defaultValue: "Cost", locale: DisplayLocale.current, comment: "Shows money instead of tokens")).tag(CostMeasure.cost)
                Text("Tokens").tag(CostMeasure.tokens)
            }
            .accessibilityLabel("Usage measure")
        }
        .pickerStyle(.segmented)
    }
}
