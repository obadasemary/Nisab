import ActivityKit
import Foundation
import NisabCore

enum ReturnPreview {
    static func seconds(arguments: [String] = ProcessInfo.processInfo.arguments) -> [TimeInterval] {
        #if DEBUG
        guard let index = arguments.firstIndex(of: "-NisabReturnPreview"), arguments.indices.contains(index + 1) else { return [] }
        return arguments[index + 1].split(separator: ",").compactMap { TimeInterval($0) }
        #else
        return []
        #endif
    }

    static func schedule(for choice: FollowChoice, now: Date) async {
        #if DEBUG
        let seconds = seconds()
        guard !seconds.isEmpty else { return }
        await ReturnAttributes.end()
        for (provider, seconds) in zip(choice.providers, seconds) {
            let item = PlannedReturn(provider: provider, resetsAt: now.addingTimeInterval(seconds))
            if seconds < 0 {
                showLate(item)
            } else {
                _ = try? await SystemActivityClient().scheduleReturn(item, relevance: 25, hasSound: false)
            }
        }
        #endif
    }

    #if DEBUG
    private static func showLate(_ item: PlannedReturn) {
        _ = try? Activity.request(
            attributes: ReturnAttributes(provider: item.provider, resetsAt: item.resetsAt, hasSound: false),
            content: ActivityContent(state: ReturnAttributes.ContentState(isLate: true), staleDate: nil, relevanceScore: 25)
        )
    }
    #endif
}
