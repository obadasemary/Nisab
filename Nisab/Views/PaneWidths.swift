import CoreGraphics

enum PaneWidths {
    static let divider: CGFloat = 1

    static func list(available: CGFloat, isAccessibilitySize: Bool, fold: ClosedRange<CGFloat>? = nil) -> CGFloat? {
        guard available >= (isAccessibilitySize ? 720 : 640) else { return nil }
        if let fold { return fold.lowerBound }
        return isAccessibilitySize ? 380 : min(340, ((available - divider) / 2).rounded(.down))
    }
}
