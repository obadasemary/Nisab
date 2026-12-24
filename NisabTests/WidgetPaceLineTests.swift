import Foundation
import NisabCore
import SwiftUI
import Testing
@testable import Nisab

@Suite @MainActor
struct WidgetPaceLineTests {
    @Test func hiddenNumbersDoNotShowTheTone() throws {
        #expect(try picture(delta: 7, redaction: []) != picture(delta: -7, redaction: []))
        #expect(try picture(delta: 7, redaction: .privacy) == picture(delta: -7, redaction: .privacy))
    }

    private func picture(delta: Int, redaction: RedactionReasons) throws -> Data {
        let snapshot = try UsageSnapshot(generatedAt: WidgetTestData.now, cliVersion: "test", macName: "Example", usageJSON: Data("""
        [{"provider":"claude","pace":{"primary":{"deltaPercent":\(delta),"expectedUsedPercent":25,"willLastToReset":true,"stage":"ahead","summary":""}},
        "usage":{"primary":{"usedPercent":32}}}]
        """.utf8))
        let entry = WidgetReadingEntry(date: WidgetTestData.now, content: WidgetContent(snapshot: snapshot, isDetailed: true, now: WidgetTestData.now))
        let canvas = VStack {
            WidgetFace(entry: entry, family: .systemExtraLarge)
                .redacted(reason: redaction)
                .frame(width: 634.5, height: 305.5)
                .displayEnvironment()
        }
        return try #require(ImageRenderer(content: canvas).uiImage?.pngData())
    }
}
