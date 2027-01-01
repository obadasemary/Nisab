import Foundation
import Testing
@testable import NisabCore

struct FollowThemeTests {
    private static let build17 = #"""
    {"changesAt":800000600,"oldReadingShows":"resetTimer","preparedAt":800000000,"rows":[\#
    {"isSession":true,"isWeeklyUsedUp":false,"observedAt":799999940,"provider":"claude","resetsAt":800007200,"usedPercent":62}]}
    """#
    private static let build18 = #"""
    {"changesAt":800000600,"look":{"besideOne":"resetTimer","compact":"rings","layout":"automatic","shows":"both"},"oldReadingShows":"resetTimer","preparedAt":800000000,"rows":[\#
    {"isSession":true,"isWeeklyUsedUp":false,"observedAt":799999940,"provider":"claude","resetsAt":800007200,"usedPercent":62,\#
    "week":{"resetsAt":800086400,"usedPercent":41,"windowMinutes":10080},"windowMinutes":300}]}
    """#

    private struct StateBeforeThemes: Decodable, Equatable {
        let rows: [FollowRow]
        let preparedAt: Date
        let changesAt: Date?
        let oldReadingShows: OldReadingShows
        let look: FollowLook?
    }

    private func encoded(_ state: FollowState) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try #require(String(bytes: encoder.encode(state), encoding: .utf8))
    }

    @Test(arguments: [build17, build18])
    func anActivityFromAnOlderBuildOpensAndIsWrittenTheSame(_ json: String) throws {
        let state = try JSONDecoder().decode(FollowState.self, from: Data(json.utf8))
        #expect(state.theme == nil)
        #expect(try encoded(state) == json)
        #expect(!state.needsUpdate(to: state.looking(state.look), at: state.preparedAt))
    }

    @Test(arguments: [build17, build18])
    func anOlderBuildIgnoresTheTheme(_ json: String) throws {
        let plain = try JSONDecoder().decode(FollowState.self, from: Data(json.utf8))
        let themed = plain.looking(plain.look, theme: "paper")
        #expect(try encoded(themed).contains(#""theme":"paper""#))
        #expect(try JSONDecoder().decode(StateBeforeThemes.self, from: Data(encoded(themed).utf8)) == JSONDecoder().decode(StateBeforeThemes.self, from: Data(json.utf8)))
    }

    @Test func aChangedThemeNeedsAnUpdate() throws {
        let plain = try JSONDecoder().decode(FollowState.self, from: Data(Self.build18.utf8))
        let themed = plain.looking(plain.look, theme: "paper")
        #expect(plain.needsUpdate(to: themed, at: plain.preparedAt))
        #expect(themed.needsUpdate(to: plain, at: plain.preparedAt))
        #expect(!themed.needsUpdate(to: themed, at: plain.preparedAt))
        #expect(themed.rows == plain.rows && themed.look == plain.look && themed.changesAt == plain.changesAt)
    }
}
