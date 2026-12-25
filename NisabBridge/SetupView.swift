import NisabCore
import SwiftUI

struct SetupView: View {
    let rows: [MacSetup.Row]
    let complete: Bool
    let status: BridgeModel
    let action: (MacSetup.Step) -> Void
    @State private var showDetails = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text((complete ? SetupText.macSetupComplete : .macSetupTitle).text())
                .font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                ForEach(rows) { row in
                    SetupRowView(row: row) { action(row.step) }
                    if row.id != rows.last?.id {
                        Divider().padding(.leading, 44)
                    }
                }
            }
            .background(.background, in: .rect(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10).strokeBorder(.quaternary, lineWidth: 1)
                    .accessibilityHidden(true)
            }

            DisclosureGroup(SetupText.details.text(), isExpanded: $showDetails) {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                    StatusView(model: status, showsActions: true)
                }
                .padding(.top, 10)
            }
        }
        .frame(maxWidth: 580)
        .frame(maxWidth: .infinity)
    }
}

private struct SetupRowView: View {
    let row: MacSetup.Row
    let action: () -> Void

    var body: some View {
        switch row.state {
        case .done:
            content(icon: "checkmark.circle.fill", tint: .green) {
                Text(SetupText.stepDone.text()).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(SetupText.stepDone.text())
        case .waiting:
            content(icon: "circle", tint: .secondary) {
                Text(SetupText.stepWaiting.text()).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(SetupText.stepWaiting.text())
        case .working(let progress):
            content(icon: "circle.dotted", tint: .accentColor) {
                if let progress {
                    ProgressView(value: progress)
                        .progressViewStyle(SetupProgressStyle())
                } else {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text(workingLabel).foregroundStyle(.secondary)
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(progress.map(percent) ?? workingLabel)
        case .needsAction(let message, let button):
            content(icon: "circle", tint: .accentColor, message: message.text()) {
                Button(button.text(), action: action).buttonStyle(.borderedProminent)
            }
            .accessibilityRepresentation {
                Button(action: action) {
                    Text(verbatim: DisplayText.joined([title, message.text(), button.text()], .comma))
                }
            }
        }
    }

    private var workingLabel: String {
        (row.step == .applications ? SetupText.stepMoving : .stepChecking).text()
    }

    private var title: String {
        switch row.step {
        case .applications: SetupText.applicationsStep.text()
        case .iCloud: "iCloud"
        case .codexBar: "CodexBar"
        case .codex: "Codex"
        }
    }

    private func content<Accessory: View>(
        icon: String, tint: Color, message: String? = nil, @ViewBuilder accessory: () -> Accessory
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundStyle(tint)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                if let message {
                    Text(message)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 6)
            accessory().fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .frame(minHeight: 46)
    }
}

private struct SetupProgressStyle: ProgressViewStyle {
    func makeBody(configuration: Configuration) -> some View {
        let fraction = configuration.fractionCompleted ?? 0
        HStack(spacing: 8) {
            Capsule().fill(.quaternary)
                .frame(width: 72, height: 5)
                .overlay(alignment: .leading) {
                    Capsule().fill(Color.accentColor)
                        .frame(width: 72 * fraction, height: 5)
                }
            Text(percent(fraction))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
    }
}

private func percent(_ fraction: Double) -> String {
    fraction.formatted(.percent.precision(.fractionLength(0)).locale(DisplayLocale.current))
}
