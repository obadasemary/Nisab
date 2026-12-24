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
            Text(complete ? SetupText.macSetupComplete : SetupText.macSetupTitle)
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

            DisclosureGroup(SetupText.details, isExpanded: $showDetails) {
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
                Text(SetupText.stepDone).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(SetupText.stepDone)
        case .waiting:
            content(icon: "circle", tint: .secondary) {
                Text(SetupText.stepWaiting).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(SetupText.stepWaiting)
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
            content(icon: "circle", tint: .accentColor, message: message) {
                Button(button, action: action).buttonStyle(.borderedProminent)
            }
            .accessibilityRepresentation {
                Button(action: action) {
                    Text("\(title), \(message), \(button)")
                }
            }
        }
    }

    private var workingLabel: String {
        row.step == .applications ? SetupText.stepMoving : SetupText.stepChecking
    }

    private var title: String {
        switch row.step {
        case .applications: SetupText.applicationsStep
        case .iCloud: SetupText.iCloudStep
        case .codexBar: SetupText.codexBarStep
        case .codex: SetupText.codexStep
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
    fraction.formatted(.percent.precision(.fractionLength(0)))
}
