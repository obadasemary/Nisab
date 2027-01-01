import NisabCore
import SwiftUI

struct CostEmptyState: View {
    let message: String

    var body: some View {
        Text(message)
            .foregroundStyle(.themeSecondary)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct CostOverviewSection: View {
    let lines: [CostTabModel.Line]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                VStack(alignment: .leading, spacing: 2) {
                    Text(line.label).font(.caption).foregroundStyle(.themeSecondary)
                    Text(line.value).font(.title3.weight(.semibold)).monospacedDigit()
                    if let detail = line.detail {
                        Text(detail).font(.caption).foregroundStyle(.themeSecondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .detailCard()
    }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), alignment: .topLeading), count: typeSize.isAccessibilitySize ? 1 : 2)
    }
}

struct CostShareSection: View {
    let lines: [CostTabModel.Line]
    let providers: [ProviderShare]
    let measure: CostMeasure

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Providers").font(.subheadline.weight(.medium))
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                VStack(alignment: .leading, spacing: 6) {
                    CostProviderLineView(line: line)
                    if providers.indices.contains(index) {
                        let provider = providers[index]
                        ThemeBar(fraction: measure == .cost ? provider.share : provider.tokenShare, fill: .provider(provider.provider), place: .share)
                            .accessibilityHidden(true)
                    }
                }
            }
        }
        .detailCard()
    }
}

private struct CostProviderLineView: View {
    let line: CostTabModel.Line
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        layout {
            Text(line.label).font(.subheadline)
            if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
            Text(line.value).font(.subheadline).monospacedDigit()
            if let detail = line.detail {
                Text(detail).font(.caption).foregroundStyle(.themeSecondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

struct CostLineView: View {
    let line: CostTabModel.Line
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(line.label).font(.subheadline)
                if let detail = line.detail {
                    Text(detail).font(.caption).foregroundStyle(.themeSecondary)
                }
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
            Text(line.value).font(.subheadline).monospacedDigit()
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

struct CostTokenTypesSection: View {
    let lines: [CostTabModel.Line]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Tokens by type").font(.subheadline.weight(.medium))
            let columns = Array(repeating: GridItem(.flexible(), alignment: .topLeading), count: typeSize.isAccessibilitySize ? 1 : 2)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(line.label).font(.caption).foregroundStyle(.themeSecondary)
                        Text(line.value).font(.headline).monospacedDigit()
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .detailCard()
    }
}

struct CostBreakdownSection: View {
    let model: CostTabModel
    @State private var byDay = false
    @State private var showAll = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Breakdown").font(.subheadline.weight(.medium))
            Picker("Breakdown", selection: $byDay) {
                Text("Model", comment: "Shows the breakdown by AI model").tag(false)
                Text(String(localized: "cost.breakdown.day", defaultValue: "Day", locale: DisplayLocale.current, comment: "Shows the breakdown by day")).tag(true)
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("Breakdown")
            .themeSegments()
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in CostLineView(line: line) }
            if byDay, !showAll, model.days.count > 7 {
                Button("Show all") { showAll = true }.themeLink()
            }
        }
        .detailCard()
    }

    private var lines: [CostTabModel.Line] { byDay ? model.visibleDays(showAll: showAll) : model.models }
}
