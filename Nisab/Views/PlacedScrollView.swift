import SwiftUI

struct PlacedScrollView<Content: View>: View {
    @State private var positions = SectionPositions()
    @State private var hasAppeared = false
    @State private var pending: String?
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
            .onPreferenceChange(SectionPositionsKey.self) { [positions] in positions.values = $0 }
            .onScrollGeometryChange(for: ScrollLayout.self) { ScrollLayout($0) } action: { _, _ in
                scrollToPending(with: reader)
            }
            .onScrollPhaseChange { oldPhase, phase, context in
                if phase == .tracking || phase == .interacting { pending = nil }
                guard phase == .idle, oldPhase != .idle, pending == nil else { return }
                save(scrolled: context.geometry.contentOffset.y + context.geometry.contentInsets.top)
            }
            .onAppear {
                guard !hasAppeared else { return }
                hasAppeared = true
                restore(with: reader)
            }
            .onChange(of: isWide) { restore(with: reader) }
            .task(id: pending) {
                guard pending != nil else { return }
                scrollToPending(with: reader)
                try? await Task.sleep(for: .seconds(1))
                if !Task.isCancelled { pending = nil }
            }
        }
    }

    private func save(scrolled: CGFloat) {
        let section = scrolled > 1 ? ScrollPlaces.top(of: positions.values.mapValues { $0 - scrolled }) : nil
        places.save(section, in: screen, isWide: isWide)
    }

    private func restore(with reader: ScrollViewProxy) {
        guard let section = places.restore(in: screen, isWide: isWide) else { return }
        pending = section
        reader.scrollTo(section, anchor: .top)
    }

    private func scrollToPending(with reader: ScrollViewProxy) {
        guard let pending else { return }
        reader.scrollTo(pending, anchor: .top)
    }
}

private struct ScrollLayout: Equatable {
    let contentSize: CGSize
    let containerSize: CGSize
    let topInset: CGFloat

    init(_ geometry: ScrollGeometry) {
        contentSize = geometry.contentSize
        containerSize = geometry.containerSize
        topInset = geometry.contentInsets.top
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
