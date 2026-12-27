import NisabCore
import SwiftUI

struct SetupChecklistModel {
    enum RowID {
        case mac, codexBar, firstReading
    }

    enum RowState {
        case done, inProgress, notYet

        var symbol: String {
            switch self {
            case .done: "checkmark.circle.fill"
            case .inProgress: "ellipsis.circle"
            case .notYet: "circle"
            }
        }

        var title: String {
            switch self {
            case .done: String(localized: "setup.state.done", defaultValue: "Done", locale: DisplayLocale.current, comment: "State of a setup step")
            case .inProgress: String(localized: "setup.state.inProgress", defaultValue: "In progress", locale: DisplayLocale.current, comment: "State of a setup step")
            case .notYet: String(localized: "setup.state.notYet", defaultValue: "Not yet", locale: DisplayLocale.current, comment: "State of a setup step")
            }
        }

        var accessibilityText: String {
            switch self {
            case .done: String(localized: "setup.spokenState.done", defaultValue: "done", locale: DisplayLocale.current, comment: "VoiceOver, after the step name")
            case .inProgress: String(localized: "setup.spokenState.inProgress", defaultValue: "in progress", locale: DisplayLocale.current, comment: "VoiceOver, after the step name")
            case .notYet: String(localized: "setup.spokenState.notYet", defaultValue: "not yet", locale: DisplayLocale.current, comment: "VoiceOver, after the step name")
            }
        }

        var tint: Color {
            switch self {
            case .done: .green
            case .inProgress: .accentColor
            case .notYet: .secondary
            }
        }
    }

    struct Row: Identifiable {
        let id: RowID
        let title: String
        let detail: String?
        let state: RowState

        var accessibilityLabel: String {
            DisplayText.joined([title, state.accessibilityText, detail].compactMap { $0 }, .comma)
        }
    }

    let setup: PhoneSetup

    var showsSendLink: Bool { !setup.macFound }

    var rows: [Row] {
        let steps = [
            (id: RowID.mac, title: String(localized: "Mac found", locale: DisplayLocale.current), detail: setup.macName, done: setup.macFound),
            (id: RowID.codexBar, title: String(localized: "CodexBar ready", locale: DisplayLocale.current), detail: nil, done: setup.codexBarReady),
            (id: RowID.firstReading, title: String(localized: "First reading", locale: DisplayLocale.current), detail: nil, done: setup.firstReading)
        ]
        let firstUnfinished = steps.firstIndex { !$0.done }
        return steps.enumerated().map { index, step in
            let state: RowState
            if step.done {
                state = .done
            } else if index == firstUnfinished {
                state = .inProgress
            } else {
                state = .notYet
            }
            return Row(id: step.id, title: step.title, detail: step.detail, state: state)
        }
    }
}

struct SetupChecklistView: View {
    @Environment(DemoMode.self) private var demoMode

    let model: SetupChecklistModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Connect your Mac")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                Text("Nisab shows the AI usage limits from your Mac.")
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 14) {
                ForEach(model.rows) { row in
                    checklistRow(row)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))

            Text(model.setup.hint.text())
                .foregroundStyle(.secondary)

            if model.showsSendLink {
                VStack(alignment: .leading, spacing: 6) {
                    ShareLink(item: HelperDownload.url) {
                        Label("Send to your Mac", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.borderedProminent)
                    Text("You can send the link with AirDrop.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            Button("Try with sample data", action: demoMode.start)
                .buttonStyle(.bordered)
                .accessibilityIdentifier("sampleData")
        }
    }

    private func checklistRow(_ row: SetupChecklistModel.Row) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: row.state.symbol)
                .foregroundStyle(row.state.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title)
                    .font(.headline)
                if let detail = row.detail {
                    Text(DisplayText.isolated(detail))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Text(row.state.title)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.accessibilityLabel)
    }
}
