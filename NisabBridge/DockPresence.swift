import AppKit
import NisabCore

@MainActor
enum DockPresence {
    static let hidesIconKey = "hideDockIcon"
    private static var icon = DockIcon(isHidden: UserDefaults.standard.bool(forKey: hidesIconKey))

    static func opened(_ window: String) {
        icon.openWindows.insert(window)
        apply()
    }

    static func closed(_ window: String) {
        icon.openWindows.subtract([window])
        apply()
    }

    static func setHidden(_ hidden: Bool) {
        let window = NSApplication.shared.keyWindow
        icon.isHidden = hidden
        apply()
        Task {
            try? await Task.sleep(for: .milliseconds(100))
            NSApplication.shared.activate(ignoringOtherApps: true)
            window?.makeKeyAndOrderFront(nil)
        }
    }

    private static func apply() {
        NSApplication.shared.setActivationPolicy(icon.isVisible ? .regular : .accessory)
    }
}
