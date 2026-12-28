import Foundation

enum FollowFeature {
    static let isEnabled = false

    static func isOn(arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        #if DEBUG
        if arguments.contains("-NisabFollowPreview") { return true }
        #endif
        return isEnabled
    }
}
