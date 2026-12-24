import SwiftUI

struct DemoBar: View {
    let exit: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        layout {
            Label("Sample data", systemImage: "flask")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            Button(action: exit) { Text("Exit", comment: "Leaves the sample data") }
                .buttonStyle(.bordered)
                .accessibilityLabel("Exit sample data")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(.regularMaterial, ignoresSafeAreaEdges: [])
    }
}

private struct DemoBarInset: ViewModifier {
    @Environment(DemoMode.self) private var demoMode

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .top, spacing: demoMode.isOn ? 8 : 0) {
            if demoMode.isOn {
                DemoBar(exit: demoMode.stop)
            }
        }
    }
}

private struct DemoBarRow: ViewModifier {
    @Environment(DemoMode.self) private var demoMode

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            if demoMode.isOn {
                DemoBar(exit: demoMode.stop)
            }
            content
        }
    }
}

extension View {
    func demoBar() -> some View {
        modifier(DemoBarInset())
    }

    func demoBarAbovePanes() -> some View {
        modifier(DemoBarRow())
    }
}
