import Foundation
import Testing
@testable import NisabCore

struct FollowChoiceTests {
    @Test func keepsTheOrder() {
        #expect(FollowChoice(["cursor", "claude", "codex"]).providers == ["cursor", "claude", "codex"])
    }

    @Test func removesRepeatsAndKeepsTheFirst() {
        #expect(FollowChoice(["codex", "claude", "codex"]).providers == ["codex", "claude"])
    }

    @Test func keepsTheFirstFive() {
        #expect(FollowChoice(["a", "b", "a", "c", "d", "e", "f"]).providers == ["a", "b", "c", "d", "e"])
    }

    @Test func leavesOutAnIdentifierThatIsTooLong() {
        let longest = String(repeating: "é", count: 32)
        let tooLong = longest + "a"
        #expect(FollowChoice([tooLong, longest, "b", "c", "d", "e"]).providers == [longest, "b", "c", "d", "e"])
    }

    @Test func savedChoiceFollowsTheSameRules() throws {
        let saved = Data(#"{"providers": ["a", "a", "b", "c", "d", "e", "f"]}"#.utf8)
        #expect(try JSONDecoder().decode(FollowChoice.self, from: saved).providers == ["a", "b", "c", "d", "e"])
    }

    @Test func savedChoiceReadsBack() throws {
        let choice = FollowChoice(["codex", "claude"])
        #expect(try JSONDecoder().decode(FollowChoice.self, from: JSONEncoder().encode(choice)) == choice)
    }
}
