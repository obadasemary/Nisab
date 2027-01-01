import SwiftUI
import UIKit

struct PageDots: UIViewRepresentable {
    static let height: CGFloat = 10

    let count: Int
    @Binding var index: Int

    func makeUIView(context: Context) -> UIPageControl {
        let dots = UIPageControl()
        dots.addAction(UIAction { [coordinator = context.coordinator] action in
            guard let dots = action.sender as? UIPageControl else { return }
            coordinator.select(dots.currentPage)
        }, for: .valueChanged)
        return dots
    }

    func updateUIView(_ dots: UIPageControl, context: Context) {
        context.coordinator.select = { index = $0 }
        let style = context.environment.themeStyle
        dots.currentPageIndicatorTintColor = style.hasSystemMarks ? .label : UIColor(style.primaryColor)
        dots.pageIndicatorTintColor = style.hasSystemMarks ? .tertiaryLabel : UIColor(style.primaryColor.opacity(0.35))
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
