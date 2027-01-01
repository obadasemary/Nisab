import NisabCore
import os
import SwiftUI
import Testing
import UIKit
@testable import Nisab

@Suite @MainActor
struct FollowCardCostTests {
    private struct Counter: TextRenderer {
        let count: OSAllocatedUnfairLock<Int>

        func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize {
            count.withLock { $0 += 1 }
            return text.sizeThatFits(proposal)
        }

        func draw(layout: Text.Layout, in context: inout GraphicsContext) {
            for line in layout { context.draw(line) }
        }
    }

    struct Card: CustomTestStringConvertible, Sendable {
        let providers: Int
        let layout: FollowLook.Layout
        let place: FollowPlace
        var testDescription: String { "\(providers) \(layout) \(place)" }

        static let all = (1...5).flatMap { providers in
            [FollowLook.Layout.automatic, .columns].flatMap { layout in
                [FollowPlace.lockScreen, .expanded].map { Card(providers: providers, layout: layout, place: $0) }
            }
        }
    }

    private func state(_ card: Card) -> FollowState {
        let providers = ["claude", "codex", "antigravity", "cursor", "gemini"]
        let rows = providers.prefix(card.providers).map { FollowSamples.row(.current, provider: $0, week: .current) }
        return FollowState(rows: rows, preparedAt: FollowSamples.evening, look: FollowLook(layout: card.layout))
    }

    @Test(arguments: Card.all)
    func theCardMeasuresFewTexts(_ card: Card) {
        let count = OSAllocatedUnfairLock(initialState: 0)
        let view = FollowLockScreenView(state: state(card), isStale: false, isSample: false, place: card.place)
            .textRenderer(Counter(count: count))
            .displayEnvironment(locale: FollowSamples.locale("en"))
        let renderer = ImageRenderer(content: view)
        renderer.proposedSize = ProposedViewSize(width: 371, height: nil)
        #expect(renderer.uiImage != nil)
        let measured = count.withLock { $0 }
        #expect(measured > 0)
        #expect(measured <= 90 * card.providers + 130)
    }

    @Test(arguments: Card.all)
    func everyRowIsOneLinkThatReadsItsValues(_ card: Card) async throws {
        try #require(ScreenElements.prepare())
        let state = state(card), locale = FollowSamples.locale("en")
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(
            rootView: FollowLockScreenView(state: state, isStale: false, isSample: false, place: card.place)
                .frame(width: 371)
                .displayEnvironment(locale: locale)
        )
        window.makeKeyAndVisible()
        let spoken = FollowModel(state, isStale: false, locale: locale).rows.map(\.spoken)
        func rows() -> [NSObject] { ScreenElements.all(in: window).filter { spoken.contains($0.accessibilityLabel ?? "") } }
        let end = ContinuousClock.now + .seconds(4)
        while rows().count < spoken.count, ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(50)) }
        #expect(rows().map(\.accessibilityLabel) == spoken)
        for row in rows() {
            #expect(row.accessibilityTraits.contains(.link) || row.accessibilityTraits.contains(.button))
            #expect(row.accessibilityFrame.width > 300 && row.accessibilityFrame.height > 12)
        }
    }
}
