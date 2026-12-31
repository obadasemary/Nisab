import UIKit

@MainActor
enum DeviceIsland {
    private static let smallestInset: CGFloat = 51

    static var isPresent: Bool {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        let inset = windows.map { max($0.safeAreaInsets.top, $0.safeAreaInsets.left, $0.safeAreaInsets.right) }.max() ?? 0
        return isPresent(on: UIDevice.current.userInterfaceIdiom, largestInset: inset)
    }

    static func isPresent(on idiom: UIUserInterfaceIdiom, largestInset: CGFloat) -> Bool {
        idiom == .phone && largestInset >= smallestInset
    }
}
