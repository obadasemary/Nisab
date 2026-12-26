#if os(macOS)
import CloudKit
import Foundation
import Testing
@testable import NisabCore

private let now = Date(timeIntervalSince1970: 1_793_214_000)

private nonisolated(nonsending) func displaying<T: Sendable>(
    _ language: String, _ body: nonisolated(nonsending) () async throws -> T
) async rethrows -> T {
    try await DisplayLocale.$testOverride.withValue(TranslatedLanguage.locale(language), operation: body)
}

private func window(used: Double, resetsIn seconds: Int, minutes: Int) -> String {
    let reset = ISO8601DateFormatter().string(from: now.addingTimeInterval(TimeInterval(seconds)))
    return "{\"usedPercent\": \(used), \"resetsAt\": \"\(reset)\", \"windowMinutes\": \(minutes)}"
}

struct WireTextTests {
    @Test(arguments: TranslatedLanguage.codes)
    func alertsStayInEnglish(_ language: String) async throws {
        let json = """
        [{"provider": "codex", "usage": {
            "primary": \(window(used: 85, resetsIn: 4_800, minutes: 300)),
            "secondary": \(window(used: 60, resetsIn: 356_400, minutes: 10_080))
          }, "pace": {"secondary": {
            "deltaPercent": 15, "expectedUsedPercent": 45, "etaSeconds": 183600, "willLastToReset": false, "stage": "ahead", "summary": ""
          }}}]
        """
        let snapshot = try UsageSnapshot(generatedAt: now, cliVersion: "0.88.2", macName: "Studio", usageJSON: Data(json.utf8))
        let events = await displaying(language) { AlertRules.evaluate(snapshot, previous: [:], settings: .defaults).filter(\.notifies).map(\.event) }

        #expect(events.map(\.title) == ["Codex weekly", "Codex weekly", "Codex session"])
        #expect(events.map(\.body) == [
            "15% ahead of pace — runs out in 2d 3h", "Runs out 2d before the reset", "80% used — resets in 1h 20m",
        ])
        for event in events {
            let record = CloudRecords.record(event)
            #expect(record["title"] as? String == event.title)
            #expect(record["body"] as? String == event.body)
        }
    }

    static let errors: [(any Error, String)] = [
        (CLIRunnerError.notFound("CodexBar"), "CodexBar is not installed on this Mac"),
        (CLIRunnerError.timedOut, "timedOut"),
        (
            NSError(domain: NSCocoaErrorDomain, code: 4, userInfo: [NSLocalizedDescriptionKey: "الملف غير موجود."]),
            "Error Domain=NSCocoaErrorDomain Code=4"
        ),
    ]

    @Test(arguments: TranslatedLanguage.codes, errors)
    func heartbeatStaysInEnglish(_ language: String, _ sample: (error: any Error, text: String)) async throws {
        let store = FakeCloudStore()
        let config = SyncEngineConfig(macName: "Studio", helperVersion: "0.1", cliVersion: "unknown")
        let engine = SyncEngine(cli: FakeCLI([.failure(sample.error)]), store: store, config: config, now: { now })

        await displaying(language) { _ = await engine.runCycle() }

        let record = try #require(store.records[CloudRecords.Heartbeat.recordName])
        #expect(record["lastError"] as? String == sample.text)
        #expect(record["lastSeenAt"] as? Date == now)
        #expect(record["cliVersion"] as? String == "0.82.0")
    }

    @Test(arguments: TranslatedLanguage.codes)
    func theAppItselfIsTranslatedHere(_ language: String) async {
        await displaying(language) { #expect(HelperError.timedOut.text() != "timedOut") }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.arguments.contains("-AppleLanguages")))
    func theMacIsInArabic() {
        #expect(Locale.current.language.languageCode == .arabic)
        #expect(12.formatted() == "١٢")
    }
}
#endif
