import SwiftUI
import UIKit

struct PageDots: UIViewRepresentable {
    static let height: CGFloat = 10

    let count: Int
    @Binding var index: Int

    func makeUIView(context: Context) -> UIPageControl {
        let dots = UIPageControl()
        dots.currentPageIndicatorTintColor = .label
        dots.pageIndicatorTintColor = .tertiaryLabel
        dots.addAction(UIAction { [coordinator = context.coordinator] action in
            guard let dots = action.sender as? UIPageControl else { return }
            coordinator.select(dots.currentPage)
        }, for: .valueChanged)
        return dots
    }

    func updateUIView(_ dots: UIPageControl, context: Context) {
        context.coordinator.select = { index = $0 }
        dots.numberOfPages = count
        dots.currentPage = index
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIPageControl, context: Context) -> CGSize? {
        CGSize(width: uiView.size(forNumberOfPages: count).width, height: Self.height)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    @MainActor final class Coordinator {
        var select: (Int) -> Void = { _ in }
    }
}
