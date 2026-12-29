import Foundation

public struct AnnouncedReturns: Codable, Equatable, Sendable {
    public enum State: String, Codable, Sendable { case pending, passed, cancelled }

    public struct Entry: Codable, Equatable, Sendable {
        public let item: PlannedReturn
        public fileprivate(set) var state: State
        public let observedAt: Date

        public init(item: PlannedReturn, state: State, observedAt: Date) {
            self.item = item
            self.state = state
            self.observedAt = observedAt
        }
    }

    public static let key = "follow.returns"
    public static let retention: TimeInterval = 1_800
    public static let tolerance: TimeInterval = 300

    public private(set) var entries: [Entry] = []
    public private(set) var blocked: [PlannedReturn] = []

    public init() {}

    public static func load(from defaults: UserDefaults?) -> AnnouncedReturns {
        defaults?.data(forKey: key).flatMap { try? JSONDecoder().decode(AnnouncedReturns.self, from: $0) } ?? AnnouncedReturns()
    }

    public func save(to defaults: UserDefaults?) {
        guard self != AnnouncedReturns(), let data = try? JSONEncoder().encode(self) else {
            defaults?.removeObject(forKey: Self.key)
            return
        }
        defaults?.set(data, forKey: Self.key)
    }

    public var pending: [Entry] { entries.filter { $0.state == .pending } }

    public var cancelled: [Entry] { entries.filter { $0.state == .cancelled } }

    public var covered: [PlannedReturn] { entries.filter { $0.state != .cancelled }.map(\.item) + blocked }

    public func hasPassed(_ item: PlannedReturn) -> Bool {
        entries.contains { $0.state == .passed && $0.item.provider == item.provider && $0.item.isSameMoment(as: item.resetsAt) }
    }

    public func covers(provider: String, resetsAt: Date) -> Bool {
        covered.contains { $0.provider == provider && $0.isSameMoment(as: resetsAt) }
    }

    public func contains(provider: String, alertKey: String, resetsAt: Date? = nil, now: Date) -> Bool {
        entries.contains { entry in
            let item = entry.item
            return item.provider == provider && entry.state != .cancelled && (entry.state == .passed || item.resetsAt <= now)
                && now < item.resetsAt.addingTimeInterval(Self.retention)
                && resetsAt.map(item.isSameMoment) ?? true
                && AlertKey.lookupKeys(
                    provider: provider, window: AlertRules.mainSessionID, rule: .sessionReset, threshold: nil, resetsAt: item.resetsAt
                ).contains(alertKey)
        }
    }

    public mutating func accept(_ item: PlannedReturn, observedAt: Date) {
        entries.removeAll { $0.state != .passed && $0.item.provider == item.provider }
        entries.append(Entry(item: item, state: .pending, observedAt: observedAt))
    }

    public mutating func cancel(_ item: PlannedReturn, now: Date) {
        settle(now: now)
        for index in entries.indices where entries[index].item == item && entries[index].state == .pending {
            entries[index].state = .cancelled
        }
    }

    public mutating func cancelAll(now: Date) -> [String] {
        settle(now: now)
        let items = pending.map(\.item)
        for item in items { cancel(item, now: now) }
        blocked = []
        return items.map(\.identifier)
    }

    public mutating func block(_ items: [PlannedReturn]) {
        blocked = items
    }

    public mutating func settle(now: Date) {
        for index in entries.indices where entries[index].state == .pending && entries[index].item.resetsAt <= now {
            entries[index].state = .passed
        }
        entries.removeAll { Self.isOver($0.item, now: now) }
        blocked.removeAll { Self.isOver($0, now: now) }
    }

    private static func isOver(_ item: PlannedReturn, now: Date) -> Bool {
        item.resetsAt.addingTimeInterval(retention) <= now
    }
}
