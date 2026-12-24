import Foundation
import NisabCore
@testable import Nisab

struct WidgetSample {
    let title: String
    let entry: WidgetReadingEntry
    var isHidden = false
}

enum ExtraLargeWidgetSamples {
    private static let date = WidgetTestData.now

    static func all() throws -> [WidgetSample] {
        let six = try snapshot([
            provider("claude", used: 71, extras: ["Fable only", "Extra"], pace: 7),
            provider("codex", used: 18, extras: ["Code review"], pace: -12),
            provider("cursor", used: 35, pace: 0),
            provider("gemini", used: 62, pace: 21),
            provider("copilot", used: 44, pace: -3),
            provider("kiro", used: 81, extras: ["Bonus"], pace: 15)
        ])
        let names = ["claude", "codex", "cursor", "gemini", "copilot", "kiro"]
        let uneven = try snapshot([antigravity(), single("cursor")])
        let unevenSix = try snapshot([antigravity(), single("cursor")] + names.prefix(4).map { provider($0, used: 50, extras: ["Extra"], pace: 7) })
        let full = try snapshot(names.prefix(3).map { provider($0, used: 100, extras: ["Fable only"], pace: 38) })
        let failed = try snapshot([provider("claude", used: 71, extras: ["Fable only"], pace: 7), #"{"provider":"codex","error":"private detail"}"#])
        let old = try snapshot([
            provider("claude", used: 71, extras: ["Fable only"], pace: 7), provider("codex", used: 18, pace: -12)
        ], at: date.addingTimeInterval(-86_400))
        return [1, 2, 3, 4, 5, 6].map { count in
            WidgetSample(title: "Providers: \(count)", entry: entry(six, selected: Array(names.prefix(count))))
        } + [
            WidgetSample(title: "Eight limits beside one", entry: entry(uneven)),
            WidgetSample(title: "Eight limits among six providers", entry: entry(unevenSix)),
            WidgetSample(title: "Old reading", entry: entry(old)),
            WidgetSample(title: "No data", entry: entry(nil)),
            WidgetSample(title: "No providers", entry: entry(try snapshot([]))),
            WidgetSample(title: "Failed and unavailable", entry: entry(failed, selected: ["claude", "codex", "amp"])),
            WidgetSample(title: "100% used", entry: entry(full)),
            WidgetSample(title: "Numbers hidden", entry: entry(six, selected: Array(names.prefix(3))), isHidden: true),
            WidgetSample(title: "Gallery", entry: entry(WidgetSamples.snapshot(at: date)))
        ]
    }

    private static func entry(_ snapshot: UsageSnapshot?, selected: [String] = []) -> WidgetReadingEntry {
        WidgetReadingEntry(date: date, content: WidgetContent(
            snapshot: snapshot, providerIdentifiers: selected, maximumProviderCount: 6, isDetailed: true, now: date
        ))
    }

    private static func snapshot(_ providers: [String], at generatedAt: Date? = nil) throws -> UsageSnapshot {
        try UsageSnapshot(
            generatedAt: generatedAt ?? date, cliVersion: "test", macName: "Example", usageJSON: Data("[\(providers.joined(separator: ","))]".utf8)
        )
    }

    private static func provider(_ name: String, used: Int, extras: [String] = [], pace: Int) -> String {
        let extraWindows = extras.enumerated().map { index, title in
            #"{"id":"extra-\#(index)","title":"\#(title)","window":\#(window(20 + index * 15, resetsIn: 482_400))}"#
        }
        return """
        {"provider":"\(name)","pace":{"secondary":{"deltaPercent":\(pace),"expectedUsedPercent":35,"etaSeconds":7200,"willLastToReset":false,"stage":"ahead","summary":""}},
        "usage":{"primary":\(window(used, resetsIn: 8_640)),"secondary":\(window(42, resetsIn: 482_400)),"extraRateWindows":[\(extraWindows.joined(separator: ","))]}}
        """
    }

    private static func single(_ name: String) -> String {
        #"{"provider":"\#(name)","rateWindowLabels":{"primary":"Plan"},"usage":{"primary":\#(window(35, resetsIn: 1_036_800))}}"#
    }

    private static func antigravity() -> String {
        let titles = ["Gemini", "Claude", "GPT", "Other"].flatMap { ["\($0) 5-hour", "\($0) weekly"] }
        let extras = titles.enumerated().map { index, title in
            #"{"id":"antigravity-quota-summary-\#(index)","title":"\#(title)","window":\#(window(85 - index * 10, resetsIn: index.isMultiple(of: 2) ? 8_640 : 482_400))}"#
        }
        return """
        {"provider":"antigravity","pace":{"primary":{"deltaPercent":7,"expectedUsedPercent":35,"willLastToReset":false,"stage":"ahead","summary":""}},
        "usage":{"primary":\(window(40, resetsIn: 482_400)),"secondary":\(window(0, resetsIn: 8_640)),"extraRateWindows":[\(extras.joined(separator: ","))]}}
        """
    }

    private static func window(_ used: Int, resetsIn seconds: TimeInterval) -> String {
        #"{"usedPercent":\#(used),"resetsAt":"\#(date.addingTimeInterval(seconds).ISO8601Format())"}"#
    }
}
