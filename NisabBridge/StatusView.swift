import AppKit
import NisabCore
import SwiftUI

struct StatusView: View {
    let model: BridgeModel
    var showsActions = false

    var body: some View {
        LabeledContent("Status", value: model.status.text())
        LabeledContent("Last push") {
            if let lastPush = model.lastPush {
                Text(lastPush, format: .display().hour().minute().second())
            } else {
                Text("Never")
            }
        }
        LabeledContent("Last error") {
            text(model.lastError.map { HelperError(wireText: $0).fullText() }, or: "None")
                .textSelection(.enabled)
                .foregroundStyle(model.lastError == nil ? .secondary : Color.red)
        }
        LabeledContent("Last cost push") {
            if let lastCostPush = model.lastCostPush {
                Text(lastCostPush, format: .display().hour().minute().second())
            } else {
                Text("Never")
            }
        }
        LabeledContent("Cost error") {
            text(model.lastCostError.map { HelperError(wireText: $0).fullText() }, or: "None")
                .textSelection(.enabled)
                .foregroundStyle(model.lastCostError == nil ? .secondary : Color.red)
        }
        LabeledContent("Last alert") { text(model.lastAlert.map(Self.alert), or: "None") }
        if let alertError = model.lastAlertError {
            LabeledContent("Last alert error") {
                Text(alertError)
                    .textSelection(.enabled)
                    .foregroundStyle(Color.red)
            }
        }
        LabeledContent("CLI path") { text(model.cliPath, or: "Not found") }
        LabeledContent("Login item") {
            VStack(alignment: .trailing) {
                Text(model.loginItemStatus.text())
                if let error = model.loginItemError {
                    Text(error)
                        .textSelection(.enabled)
                        .foregroundStyle(.red)
                }
            }
        }
        if showsActions {
            HStack {
                Button("Sync now") { model.syncNow() }
                    .keyboardShortcut(.defaultAction)
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
            }
        }
    }

    private func text(_ value: String?, or placeholder: LocalizedStringKey) -> Text {
        value.map { Text(verbatim: $0) } ?? Text(placeholder)
    }

    private static func alert(_ event: AlertEvent) -> String {
        guard let message = AlertMessage(provider: event.provider, title: event.title, body: event.body) else {
            return "\(event.title): \(event.body)"
        }
        return "\(message.title()): \(message.body())"
    }
}
