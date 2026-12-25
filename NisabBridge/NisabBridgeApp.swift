import AppKit
import CloudKit
import NisabCore
import os
import ServiceManagement
import SwiftUI

final class BridgeAppDelegate: NSObject, NSApplicationDelegate {
    var reopenStatus: (() -> Void)?

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard let reopenStatus else { return true }
        reopenStatus()
        return false
    }
}

@main
struct NisabBridgeApp: App {
    @NSApplicationDelegateAdaptor(BridgeAppDelegate.self) private var appDelegate
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow
    @AppStorage("showMenuBarItem") private var showMenuBarItem = true
    @State private var model: BridgeModel
    @State private var setup: SetupModel
    @State private var remote: RemoteAccessModel
    @State private var showsChecklist: Bool
    @State private var updates: BridgeUpdates
    private let presentSetupAtLaunch: Bool
    private static let statusWindowID = "status"
    static let openAtLoginKey = "openAtLogin"

    init() {
        CoreStrings.load()
        let model = BridgeModel()
        let remote = RemoteAccessModel(bridge: model)
        let defaults = UserDefaults.standard
        let stored = defaults.object(forKey: "setupCompleted") as? Bool
        let completed = MacSetupInputs.setupCompleted(stored: stored) {
            try BridgeModel.compatibilityStorage(create: false).loadState()
        }
        if stored == nil { defaults.set(completed, forKey: "setupCompleted") }

        let identifier = Bundle.main.bundleIdentifier ?? "com.SamuraiStudios.NisabBridge"
        let relocator = AppRelocator(
            systemApplications: URL(filePath: "/Applications", directoryHint: .isDirectory),
            userApplications: FileManager.default.homeDirectoryForCurrentUser.appending(path: "Applications", directoryHint: .isDirectory),
            bundleIdentifier: identifier,
            apps: AppRelocationWorkspace(bundleIdentifier: identifier)
        )
        let inApplications = !Self.registersLoginItem || relocator.isInstalled(Bundle.main.bundleURL)
        let updates = BridgeUpdates(bridge: model, inApplications: inApplications)
        if inApplications {
            Self.updateLoginItem(defaults.object(forKey: Self.openAtLoginKey) as? Bool ?? true, model: model)
            model.start()
            remote.start()
            updates.start()
        }
        presentSetupAtLaunch = !completed || !inApplications
        _showsChecklist = State(initialValue: presentSetupAtLaunch)
        _model = State(initialValue: model)
        _remote = State(initialValue: remote)
        _updates = State(initialValue: updates)
        _setup = State(initialValue: SetupModel(bridge: model, relocator: relocator, inApplications: inApplications, completed: completed))
    }

    var body: some Scene {
        statusWindow
        updateWindow
        MenuBarExtra("Nisab Bridge", systemImage: "text.alignleft", isInserted: $showMenuBarItem) {
            BridgeMenu(model: model, updates: updates, showSettings: showSettings(using:))
                .displayLanguage()
        }
        .menuBarExtraStyle(.menu)
    }

    private var statusWindow: some Scene {
        appDelegate.reopenStatus = { [setup, openWindow, checklist = $showsChecklist] in
            if setup.completed, setup.inApplications { checklist.wrappedValue = false }
            NSApplication.shared.setActivationPolicy(.regular)
            openWindow(id: Self.statusWindowID)
            NSApplication.shared.activate()
        }
        return Window("Nisab Bridge", id: Self.statusWindowID) {
            windowContent.displayLanguage()
        }
        .defaultSize(width: 480, height: 520)
        .windowResizability(.contentMinSize)
        .restorationBehavior(.disabled)
        .defaultLaunchBehavior(presentSetupAtLaunch ? .presented : .suppressed)
    }

    private var updateWindow: some Scene {
        updates.flow.show = { [openWindow] inFront in
            openWindow(id: BridgeUpdates.windowID)
            if inFront { NSApplication.shared.activate() }
        }
        updates.flow.hide = { [flow = updates.flow, dismissWindow] in
            Task { if !flow.isShown { dismissWindow(id: BridgeUpdates.windowID) } }
        }
        updates.showSetup = { [openWindow, checklist = $showsChecklist] in
            checklist.wrappedValue = true
            openWindow(id: Self.statusWindowID)
            NSApplication.shared.activate()
        }
        return Window("Nisab Bridge Update", id: BridgeUpdates.windowID) {
            BridgeUpdateView(updates: updates)
                .displayLanguage()
                .onAppear { DockPresence.opened(BridgeUpdates.windowID) }
                .onDisappear {
                    updates.flow.close()
                    DockPresence.closed(BridgeUpdates.windowID)
                }
        }
        .windowResizability(.contentSize)
        .restorationBehavior(.disabled)
        .defaultLaunchBehavior(.suppressed)
    }

    private var windowContent: some View {
        ZStack {
            if showsChecklist {
                setupWindow
            } else {
                BridgeSettings(
                    model: model, updates: updates, remote: remote, showMenuBarItem: $showMenuBarItem,
                    showSetup: { showsChecklist = true }
                )
            }
        }
        .onAppear {
            DockPresence.opened(Self.statusWindowID)
            NSApplication.shared.activate()
        }
        .onDisappear {
            if setup.completed, setup.inApplications { showsChecklist = false }
            DockPresence.closed(Self.statusWindowID)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            if setup.inApplications { model.loginItemStatus = Self.loginItemStatus() }
        }
    }

    private func showSettings(using action: OpenWindowAction) {
        if setup.completed, setup.inApplications { showsChecklist = false }
        NSApplication.shared.setActivationPolicy(.regular)
        action(id: Self.statusWindowID)
        NSApplication.shared.activate()
    }

    private var setupWindow: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SetupView(rows: setup.rows, complete: setup.checklist.isComplete, status: model, action: setup.perform)
                if setup.completed, setup.inApplications {
                    Button("Settings…") { showsChecklist = false }
                }
            }
            .padding(22)
        }
        .frame(minWidth: 400, minHeight: 300)
        .onAppear {
            if setup.inApplications { model.loginItemStatus = Self.loginItemStatus() }
            NSApplication.shared.activate()
            setup.refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in setup.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: .CKAccountChanged).receive(on: RunLoop.main)) { _ in setup.refresh() }
        .onChange(of: model.cliPath) { setup.refreshCodexBar() }
    }

    private static let logger = Logger(subsystem: "com.SamuraiStudios.NisabBridge", category: "lifecycle")

    #if DEBUG
    static let registersLoginItem = false
    #else
    static let registersLoginItem = true
    #endif

    private static func loginItemStatus() -> LoginItemStatus {
        guard registersLoginItem else { return .offInDebug }
        return describe(SMAppService.mainApp.status)
    }

    static func updateLoginItem(_ enabled: Bool, model: BridgeModel) {
        model.loginItemError = nil
        defer { model.loginItemStatus = loginItemStatus() }
        guard registersLoginItem else { return }
        let service = SMAppService.mainApp
        let status = service.status
        let registered = status == .enabled || status == .requiresApproval
        do {
            switch (enabled, registered) {
            case (true, false): try service.register()
            case (false, true): try service.unregister()
            default: break
            }
        } catch {
            let description = error.localizedDescription
            logger.error("Could not change the login item: \(description, privacy: .public)")
            model.loginItemError = description
        }
    }

    private static func describe(_ status: SMAppService.Status) -> LoginItemStatus {
        switch status {
        case .enabled: .enabled
        case .requiresApproval: .needsApproval
        case .notRegistered: .notRegistered
        case .notFound: .notFound
        @unknown default: .unknown
        }
    }
}

extension View {
    func displayLanguage() -> some View {
        environment(\.locale, DisplayLocale.current)
            .environment(\.layoutDirection, DisplayLocale.current.isArabic ? .rightToLeft : .leftToRight)
    }
}
