import AppKit
import NisabCore
import SwiftUI

struct BridgeSettings: View {
    @AppStorage(NisabBridgeApp.openAtLoginKey) private var openAtLogin = true
    @AppStorage(DockPresence.hidesIconKey) private var hidesDockIcon = false
    let model: BridgeModel
    let updates: BridgeUpdates
    let remote: RemoteAccessModel
    @Binding var showMenuBarItem: Bool
    let showSetup: () -> Void

    var body: some View {
        Form {
            Section {
                Toggle("Open at login", isOn: loginPreference)
                    .toggleStyle(.switch)
                if let error = model.loginItemError {
                    Text(error).foregroundStyle(.red).textSelection(.enabled)
                } else if openAtLogin, model.loginItemStatus == .needsApproval {
                    Text(model.loginItemStatus.text()).foregroundStyle(.secondary)
                }
                Toggle("Show in menu bar", isOn: $showMenuBarItem)
                    .toggleStyle(.switch)
                Toggle(isOn: $hidesDockIcon) {
                    Text("Hide Dock icon")
                    Text("⌘Q still works while a Nisab Bridge window is in front.")
                }
                .toggleStyle(.switch)
                .onChange(of: hidesDockIcon) { DockPresence.setHidden(hidesDockIcon) }
                if hidesDockIcon, !showMenuBarItem {
                    Button("Quit Nisab Bridge") { NSApplication.shared.terminate(nil) }
                }
            }
            RemoteAccessSection(model: remote, isRestarting: updates.flow.isRestarting)
            Section {
                LabeledContent("Full Disk Access") {
                    Button("Open Settings") {
                        let pane = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!
                        NSWorkspace.shared.open(pane)
                    }
                }
                LabeledContent("Setup steps") {
                    Button("Show", action: showSetup)
                }
                LabeledContent("Last sync") {
                    HStack {
                        lastSync.foregroundStyle(.secondary)
                        Button("Sync Now") { model.syncNow() }
                    }
                }
                LabeledContent("Version") {
                    HStack {
                        Text(verbatim: DisplayText.isolated("\(BridgeVersion.current) (\(BridgeVersion.build))"))
                            .foregroundStyle(.secondary)
                        if updates.flow.isReady {
                            Button("Restart to Update") { updates.flow.choose(.install) }
                        } else {
                            Button("Check for Updates", action: updates.check)
                        }
                    }
                }
                if updates.installsUpdates {
                    Toggle("Check for updates automatically", isOn: automaticChecks)
                        .toggleStyle(.switch)
                }
            }
            DisclosureGroup("Details") {
                StatusView(model: model)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 480, minHeight: 355)
        .onAppear(perform: remote.settingsOpened)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            Task { await remote.loadDevices() }
        }
    }

    private var lastSync: Text {
        model.lastPush.map { Text(verbatim: Self.syncTime($0)) } ?? Text("Not synced yet")
    }

    private var loginPreference: Binding<Bool> {
        Binding(get: { openAtLogin }, set: { enabled in
            openAtLogin = enabled
            NisabBridgeApp.updateLoginItem(enabled, model: model)
        })
    }

    private var automaticChecks: Binding<Bool> {
        Binding(get: { updates.checksAutomatically }, set: { updates.setChecksAutomatically($0) })
    }

    static func syncTime(_ date: Date) -> String {
        date.formatted(.verbatim(
            "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)",
            locale: DisplayLocale.current, timeZone: .current, calendar: DisplayLocale.current.displayCalendar()
        ))
    }
}

enum BridgeVersion {
    static let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
    static let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
}
