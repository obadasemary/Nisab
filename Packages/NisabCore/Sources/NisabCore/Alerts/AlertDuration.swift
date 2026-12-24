import Foundation

public enum AlertDuration: Sendable, Equatable {
    case minutes(Int)
    case hours(Int, minutes: Int)
    case days(Int, hours: Int)

    public init(seconds: Int) {
        if seconds < 3600 {
            self = .minutes(seconds / 60)
        } else if seconds < 86_400 {
            self = .hours(seconds / 3600, minutes: seconds % 3600 / 60)
        } else {
            self = .days(seconds / 86_400, hours: seconds % 86_400 / 3600)
        }
    }

    init?(wireText: some StringProtocol) {
        let parts = wireText.split(separator: " ")
        guard let first = parts.first, let value = Int(first.dropLast()), parts.count <= 2 else { return nil }
        let second = parts.count == 2 ? Int(parts[1].dropLast()) : 0
        guard let second else { return nil }
        switch first.last {
        case "m" where (0..<60).contains(value): self = .minutes(value)
        case "h" where (1..<24).contains(value) && (0..<60).contains(second): self = .hours(value, minutes: second)
        case "d" where value > 0 && (0..<24).contains(second): self = .days(value, hours: second)
        default: return nil
        }
        guard self.wireText == wireText else { return nil }
    }

    var wireText: String {
        switch self {
        case let .minutes(minutes): "\(minutes)m"
        case .hours(let hours, minutes: 0): "\(hours)h"
        case let .hours(hours, minutes): "\(hours)h \(minutes)m"
        case .days(let days, hours: 0): "\(days)d"
        case let .days(days, hours): "\(days)d \(hours)h"
        }
    }
}
