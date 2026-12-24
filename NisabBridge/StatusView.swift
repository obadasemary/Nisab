import AppKit
import SwiftUI

struct StatusView: View {
    let model: BridgeModel
    var showsActions = false

    var body: some View {
        LabeledContent("Status", value: model.status.text)
        LabeledContent("Last push") {
            if let lastPush = model.lastPush {
                Text(lastPush, format: .dateTime.hour().minute().second())
            } else {
                Text("Never")
            }
        }
        LabeledContent("Last error") {
            Text(model.lastError ?? "None")
                .textSelection(.enabled)
                .foregroundStyle(model.lastError == nil ? .secondary : Color.red)
        }
        LabeledContent("Last cost push") {
            if let lastCostPush = model.lastCostPush {
                Text(lastCostPush, format: .dateTime.hour().minute().second())
            } else {
                Text("Never")
            }
        }
        LabeledContent("Cost error") {
            Text(model.lastCostError ?? "None")
                .textSelection(.enabled)
                .foregroundStyle(model.lastCostError == nil ? .secondary : Color.red)
        }
        LabeledContent("Last alert", value: model.lastAlert ?? "None")
        if let alertError = model.lastAlertError {
            LabeledContent("Last alert error") {
                Text(alertError)
                    .textSelection(.enabled)
                    .foregroundStyle(Color.red)
            }
        }
        LabeledContent("CLI path", value: model.cliPath ?? "Not found")
        LabeledContent("Login item") {
            VStack(alignment: .trailing) {
                Text(model.loginItemStatus.text)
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
}
