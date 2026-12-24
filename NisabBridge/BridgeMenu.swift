import AppKit
import SwiftUI

struct BridgeMenu: View {
    @Environment(\.openWindow) private var openWindow
    let model: BridgeModel
    let updates: BridgeUpdates
    let showSettings: (OpenWindowAction) -> Void

    var body: some View {
        Text(model.status.menuText(lastError: model.lastError))
        Text(model.lastPush.map { "Last sync \(BridgeSettings.syncTime($0))" } ?? "Not synced yet")
        Divider()
        Button("Sync Now") { model.syncNow() }
            .keyboardShortcut("r")
        Button("Settings…") { showSettings(openWindow) }
            .keyboardShortcut(",")
        Button("Check for Updates…") {
            showSettings(openWindow)
            updates.check()
        }
        .disabled(updates.isChecking)
        Divider()
        Button("Quit Nisab Bridge") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }
}
