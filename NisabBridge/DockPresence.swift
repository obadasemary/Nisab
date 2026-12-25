import AppKit

@MainActor
enum DockPresence {
    private static var openWindows: Set<String> = []

    static func opened(_ window: String) {
        openWindows.insert(window)
        NSApplication.shared.setActivationPolicy(.regular)
    }

    static func closed(_ window: String) {
        openWindows.remove(window)
        if openWindows.isEmpty { NSApplication.shared.setActivationPolicy(.accessory) }
    }
}
