import SwiftUI

enum Fold {
    static func range(of frames: [CGRect], width: CGFloat) -> ClosedRange<CGFloat>? {
        frames
            .first { $0.height > $0.width && $0.minX > 0 && $0.maxX < width }
            .map { $0.minX...$0.maxX }
    }
}

extension GeometryProxy {
    var fold: ClosedRange<CGFloat>? {
        #if canImport(SwiftUI, _version: 8.0.85)
        if #available(iOS 27.1, *) {
            return Fold.range(of: reservedRegions(kind: .division).map(\.frame), width: size.width)
        }
        #endif
        return nil
    }
}

extension ClosedRange<CGFloat> {
    var length: CGFloat { upperBound - lowerBound }

    func shifted(by distance: CGFloat) -> ClosedRange<CGFloat> {
        lowerBound + distance...upperBound + distance
    }
}
