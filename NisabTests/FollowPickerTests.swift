import NisabCore
import Testing
@testable import Nisab

struct FollowPickerTests {
    private let six = ["claude", "codex", "cursor", "gemini", "antigravity", "copilot"]

    @Test func aRepeatedProviderIsOfferedOnce() {
        var picker = FollowPicker(saved: FollowChoice([]), available: ["claude", "claude", "codex", "cursor", "gemini", "antigravity"])
        #expect(picker.chosen == ["claude", "codex", "cursor"])
        #expect(picker.others == ["gemini", "antigravity"])
        picker.add("gemini")
        picker.add("antigravity")
        #expect(picker.choice.providers.count == 5)
    }

    @Test func firstTimeSuggestsTheFirstThree() {
        let picker = FollowPicker(saved: FollowChoice([]), available: six)
        #expect(picker.chosen == ["claude", "codex", "cursor"])
        #expect(picker.others == ["gemini", "antigravity", "copilot"])
    }

    @Test func savedChoiceKeepsItsOrderAndAMissingProvider() {
        let picker = FollowPicker(saved: FollowChoice(["cursor", "gone", "claude"]), available: ["claude", "codex", "cursor"])
        #expect(picker.chosen == ["cursor", "gone", "claude"])
        #expect(picker.others == ["codex"])
    }

    @Test func aSixthProviderCannotBeAdded() {
        var picker = FollowPicker(saved: FollowChoice(Array(six.prefix(4))), available: six)
        picker.add("antigravity")
        #expect(!picker.canAdd)
        picker.add("copilot")
        #expect(picker.chosen == Array(six.prefix(5)))
    }

    @Test func removingAndMovingChangeTheOrder() {
        var picker = FollowPicker(saved: FollowChoice(["claude", "codex", "cursor"]), available: six)
        picker.move(from: [2], to: 0)
        #expect(picker.chosen == ["cursor", "claude", "codex"])
        picker.remove(at: [1])
        #expect(picker.chosen == ["cursor", "codex"])
        #expect(picker.others.first == "claude")
    }

    @Test func aLongIdentifierIsNotOffered() {
        let long = String(repeating: "a", count: FollowChoice.maximumIdentifierBytes + 1)
        #expect(FollowPicker(saved: FollowChoice([]), available: [long, "claude"]).chosen == ["claude"])
        #expect(FollowPicker(saved: FollowChoice(["claude"]), available: [long, "claude"]).others.isEmpty)
    }

    @Test func onlyAChangedChoiceCanBeUpdated() {
        var picker = FollowPicker(saved: FollowChoice(["claude", "codex"]), available: six)
        #expect(!picker.canSubmit(isFollowing: true, current: FollowChoice(["claude", "codex"])))
        #expect(picker.canSubmit(isFollowing: false, current: FollowChoice(["claude", "codex"])))
        picker.move(from: [1], to: 0)
        #expect(picker.canSubmit(isFollowing: true, current: FollowChoice(["claude", "codex"])))
        picker.remove(at: [0, 1])
        #expect(!picker.canSubmit(isFollowing: false, current: FollowChoice([])))
    }
}
