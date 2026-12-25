import AppKit
import SwiftUI

struct BridgeMenu: View {
    @Environment(\.openWindow) private var openWindow
    let model: BridgeModel
    let updates: BridgeUpdates
    let showSettings: (OpenWindowAction) -> Void

    var body: some View {
        Text(model.status.menuText(lastError: model.lastError))
        if let lastPush = model.lastPush {
            Text("Last sync \(BridgeSettings.syncTime(lastPush))", comment: "Menu bar: a time such as 14:05")
        } else {
            Text("Not synced yet")
        }
        Divider()
        Button("Sync Now") { model.syncNow() }
            .keyboardShortcut("r")
        Button("Settings…") { showSettings(openWindow) }
            .keyboardShortcut(",")
        if updates.flow.isReady {
            Button { updates.flow.choose(.install) } label: {
                Text("Restart to Update", comment: "Restarts Nisab Bridge, not the Mac")
            }
        } else if let version = updates.flow.offeredVersion {
            Button { updates.check() } label: {
                Text("Update to \(version)…", comment: "Menu bar: a version of Nisab Bridge, such as 0.2")
            }
        } else {
            Button("Check for Updates…") { updates.check() }
        }
        Divider()
        Button("Quit Nisab Bridge") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }
}
