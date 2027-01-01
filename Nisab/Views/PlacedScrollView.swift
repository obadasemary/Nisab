import SwiftUI

struct PlacedScrollView<Content: View>: View {
    @State private var positions = SectionPositions()
    @State private var hasAppeared = false
    private let screen: ScrollPlaces.Screen
    private let places: ScrollPlaces
    private let isWide: Bool
    private let content: Content

    init(_ screen: ScrollPlaces.Screen, places: ScrollPlaces, isWide: Bool, @ViewBuilder content: () -> Content) {
        self.screen = screen
        self.places = places
        self.isWide = isWide
        self.content = content()
    }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                content.coordinateSpace(.named(SectionPositions.space))
            }
            .themeScreen()
            .onPreferenceChange(SectionPositionsKey.self) { [positions] in positions.values = $0 }
            .onScrollPhaseChange { oldPhase, phase, context in
                guard phase == .idle, oldPhase != .idle else { return }
                save(scrolled: context.geometry.contentOffset.y + context.geometry.contentInsets.top)
            }
            .onAppear {
                guard !hasAppeared else { return }
                hasAppeared = true
                restore(with: reader)
            }
            .onChange(of: isWide) { restore(with: reader) }
        }
    }

    private func save(scrolled: CGFloat) {
        let section = scrolled > 1 ? ScrollPlaces.top(of: positions.values.mapValues { $0 - scrolled }) : nil
        places.save(section, in: screen, isWide: isWide)
    }

    private func restore(with reader: ScrollViewProxy) {
        guard let section = places.restore(in: screen, isWide: isWide) else { return }
        reader.scrollTo(section, anchor: .top)
    }
}

@MainActor
private final class SectionPositions {
    nonisolated static let space = "sections"
    var values: [String: CGFloat] = [:]
}

private struct SectionPositionsKey: PreferenceKey {
    static let defaultValue: [String: CGFloat] = [:]

    static func reduce(value: inout [String: CGFloat], nextValue: () -> [String: CGFloat]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    func scrollSection(_ name: String) -> some View {
        background {
            GeometryReader { proxy in
                Color.clear.preference(key: SectionPositionsKey.self, value: [name: proxy.frame(in: .named(SectionPositions.space)).minY])
            }
        }
        .id(name)
    }
}
