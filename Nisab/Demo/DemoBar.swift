import SwiftUI

struct DemoBar: View {
    let exit: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.themeStyle) private var style

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        layout {
            Label("Sample data", systemImage: "flask")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            Button(action: exit) { Text("Exit", comment: "Leaves the sample data") }
                .buttonStyle(.bordered)
                .themeButtonLabel()
                .accessibilityLabel("Exit sample data")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(style.strip, ignoresSafeAreaEdges: [])
        .themeText()
    }
}

private struct DemoBarInset: ViewModifier {
    @Environment(DemoMode.self) private var demoMode
    let isShown: Bool

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .top, spacing: isShown && demoMode.isOn ? 8 : 0) {
            if isShown, demoMode.isOn {
                DemoBar(exit: demoMode.stop)
            }
        }
    }
}

private struct DemoBarRow: ViewModifier {
    @Environment(DemoMode.self) private var demoMode
    let isShown: Bool

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            if isShown, demoMode.isOn {
                DemoBar(exit: demoMode.stop)
            }
            content
        }
    }
}

extension View {
    func demoBar(isShown: Bool = true) -> some View {
        modifier(DemoBarInset(isShown: isShown))
    }

    func demoBarAbovePanes(isShown: Bool) -> some View {
        modifier(DemoBarRow(isShown: isShown))
    }
}
