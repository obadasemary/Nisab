import NisabCore
import SwiftUI

struct FollowPicker: Equatable {
    static let suggested = 3

    private(set) var chosen: [String]
    private let available: [String]

    init(saved: FollowChoice, available: [String]) {
        var seen: Set<String> = []
        self.available = available.filter { FollowChoice([$0]).providers == [$0] && seen.insert($0).inserted }
        chosen = saved.providers.isEmpty ? Array(self.available.prefix(Self.suggested)) : saved.providers
    }

    var choice: FollowChoice { FollowChoice(chosen) }
    var others: [String] { available.filter { !chosen.contains($0) } }
    var canAdd: Bool { chosen.count < FollowChoice.maximum }

    mutating func add(_ provider: String) {
        guard canAdd, others.contains(provider) else { return }
        chosen.append(provider)
    }

    mutating func remove(at offsets: IndexSet) {
        chosen.remove(atOffsets: offsets)
    }

    mutating func move(from offsets: IndexSet, to destination: Int) {
        chosen.move(fromOffsets: offsets, toOffset: destination)
    }

    func canSubmit(isFollowing: Bool, current: FollowChoice) -> Bool {
        !chosen.isEmpty && !(isFollowing && choice == current)
    }
}
