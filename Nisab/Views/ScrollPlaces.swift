import CoreGraphics

@MainActor
final class ScrollPlaces {
    enum Screen: Hashable {
        case cost
        case details(String)
    }

    private struct Place {
        let section: String
        var isWide: Bool
    }

    private var places: [Screen: Place] = [:]

    func section(in screen: Screen) -> String? {
        places[screen]?.section
    }

    func save(_ section: String?, in screen: Screen, isWide: Bool = false) {
        places[screen] = section.map { Place(section: $0, isWide: isWide) }
    }

    func restore(in screen: Screen, isWide: Bool) -> String? {
        guard let place = places[screen], place.isWide != isWide else { return nil }
        places[screen]?.isWide = isWide
        return place.section
    }

    func layoutChanged(isWide: Bool) {
        for screen in places.keys { places[screen]?.isWide = isWide }
    }

    func clear() {
        places = [:]
    }

    nonisolated static func top(of sections: [String: CGFloat]) -> String? {
        sections
            .filter { $0.value <= 1 }
            .max { ($0.value, $1.key) < ($1.value, $0.key) }?
            .key
    }
}
