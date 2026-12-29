import UIKit

@MainActor
enum ScreenElements {
    private static let isReady: Bool = {
        guard let library = dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW) ?? dlopen(simulatorPath, RTLD_NOW),
              let symbol = dlsym(library, "_AXSSetAutomationEnabled") else { return false }
        typealias Setter = @convention(c) (Int32) -> Void
        unsafeBitCast(symbol, to: Setter.self)(1)
        return true
    }()

    private static var simulatorPath: String {
        (ProcessInfo.processInfo.environment["IPHONE_SIMULATOR_ROOT"] ?? "") + "/usr/lib/libAccessibility.dylib"
    }

    static func prepare() -> Bool { isReady }

    static func first(_ identifier: String, in window: UIWindow) -> NSObject? {
        all(in: window).first { self.identifier(of: $0) == identifier }
    }

    private static func identifier(of element: NSObject) -> String? {
        let key = #selector(getter: UIAccessibilityIdentification.accessibilityIdentifier)
        guard element.responds(to: key) else { return nil }
        return element.value(forKey: NSStringFromSelector(key)) as? String
    }

    static func all(in root: NSObject) -> [NSObject] {
        var found: [NSObject] = [root]
        let children = (root.accessibilityElements as? [NSObject] ?? []) + ((root as? UIView)?.subviews ?? [])
        for child in children where child !== root { found += all(in: child) }
        return found
    }
}
