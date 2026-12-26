import CoreGraphics

enum PaneWidths {
    static let divider: CGFloat = 1

    static func list(available: CGFloat, isAccessibilitySize: Bool) -> CGFloat? {
        if isAccessibilitySize {
            return available < 720 ? nil : 380
        }
        return available < 640 ? nil : min(340, ((available - divider) / 2).rounded(.down))
    }
}
