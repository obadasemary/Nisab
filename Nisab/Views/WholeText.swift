import SwiftUI

private struct WholeTextRenderer: TextRenderer {
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout {
            context.draw(line)
        }
    }
}

private struct WholeTextModifier: ViewModifier {
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        if typeSize.isAccessibilitySize {
            content.textRenderer(WholeTextRenderer())
        } else {
            content
        }
    }
}

extension View {
    func wholeText() -> some View {
        modifier(WholeTextModifier())
    }
}
