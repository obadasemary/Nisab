import Foundation
import NisabCore

enum WidgetSamples {
    static func snapshot(at date: Date, usedPercent: Int = 32) -> UsageSnapshot? {
        let soon = date.addingTimeInterval(8_640).ISO8601Format()
        let later = date.addingTimeInterval(482_400).ISO8601Format()
        let primaryReset = usedPercent == 100 ? later : soon
        let json = """
        [
            {"provider":"codex",\(pace(-12)),"usage":{
                "primary":{"usedPercent":\(usedPercent),"resetsAt":"\(primaryReset)"},
                "secondary":{"usedPercent":64,"resetsAt":"\(later)"}
            }},
            {"provider":"claude",\(pace(7)),"usage":{
                "primary":{"usedPercent":48,"resetsAt":"\(soon)"},
                "secondary":{"usedPercent":73,"resetsAt":"\(later)"}
            }},
            {"provider":"cursor",\(pace(0)),"usage":{
                "primary":{"usedPercent":21,"resetsAt":"\(soon)"},
                "secondary":{"usedPercent":55,"resetsAt":"\(later)"}
            }},
            {"provider":"gemini",\(pace(-5)),"usage":{
                "primary":{"usedPercent":37,"resetsAt":"\(soon)"},
                "secondary":{"usedPercent":62,"resetsAt":"\(later)"}
            }},
            {"provider":"copilot",\(pace(-3)),"usage":{
                "primary":{"usedPercent":18,"resetsAt":"\(soon)"},
                "secondary":{"usedPercent":44,"resetsAt":"\(later)"}
            }},
            {"provider":"kiro",\(pace(9)),"usage":{
                "primary":{"usedPercent":53,"resetsAt":"\(soon)"},
                "secondary":{"usedPercent":81,"resetsAt":"\(later)"}
            }}
        ]
        """
        return try? UsageSnapshot(generatedAt: date, cliVersion: "", macName: "", usageJSON: Data(json.utf8))
    }

    private static func pace(_ delta: Int) -> String {
        #""pace":{"secondary":{"deltaPercent":\#(delta),"expectedUsedPercent":50,"willLastToReset":true,"stage":"onTrack","summary":""}}"#
    }
}
