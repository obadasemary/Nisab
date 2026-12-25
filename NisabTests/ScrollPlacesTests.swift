import CoreGraphics
import Testing
@testable import Nisab

@Suite @MainActor struct ScrollPlacesTests {
    @Test func topIsTheLastSectionThatReachedTheTop() {
        #expect(ScrollPlaces.top(of: ["limits": -420, "pace": -80, "cost": 260]) == "pace")
        #expect(ScrollPlaces.top(of: ["limits": 0, "pace": 300]) == "limits")
        #expect(ScrollPlaces.top(of: ["limits": 1, "pace": 300]) == "limits")
        #expect(ScrollPlaces.top(of: ["limits": 40, "pace": 300]) == nil)
        #expect(ScrollPlaces.top(of: [:]) == nil)
    }

    @Test func topIsStableWhenTwoColumnsStartTogether() {
        #expect(ScrollPlaces.top(of: ["share": -10, "headline": -10, "pickers": -80]) == "headline")
    }

    @Test func eachProviderHasItsOwnPlace() {
        let places = ScrollPlaces()
        places.save("cost", in: .details("claude"))
        #expect(places.section(in: .details("claude")) == "cost")
        #expect(places.section(in: .details("codex")) == nil)
    }

    @Test func placeIsRestoredOnceAndOnlyInTheOtherLayout() {
        let places = ScrollPlaces()
        places.save("cost", in: .details("claude"), isWide: false)
        #expect(places.restore(in: .details("claude"), isWide: false) == nil)
        #expect(places.restore(in: .details("claude"), isWide: true) == "cost")
        #expect(places.restore(in: .details("claude"), isWide: true) == nil)
        #expect(places.restore(in: .details("claude"), isWide: false) == "cost")
    }

    @Test func returningToTheTopForgetsThePlace() {
        let places = ScrollPlaces()
        places.save("cost", in: .cost, isWide: false)
        places.save(nil, in: .cost, isWide: false)
        #expect(places.restore(in: .cost, isWide: true) == nil)
    }
}
