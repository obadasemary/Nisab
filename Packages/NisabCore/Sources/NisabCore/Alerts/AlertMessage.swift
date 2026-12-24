import Foundation

public struct AlertMessage: Sendable, Equatable {
    public enum Fact: Sendable, Equatable {
        case aheadOfPace(percent: Int, runsOutIn: AlertDuration?)
        case runsOutEarly(by: AlertDuration)
        case usedUp(resetsIn: AlertDuration)
        case used(percent: Int, resetsIn: AlertDuration?)
        case resetNewWindow
        case resetAvailable(AlertDuration)
        case resetHours(Int)
    }

    public let providerName: String
    public let windowName: String
    public let fact: Fact

    public init(provider: String, windowName: String, fact: Fact) {
        providerName = provider.prefix(1).uppercased() + provider.dropFirst()
        self.windowName = windowName
        self.fact = fact
    }

    public init?(provider: String, title: String, body: String) {
        guard let fact = Fact(wireText: body) else { return nil }
        let name = provider.prefix(1).uppercased() + provider.dropFirst()
        guard !name.isEmpty, let window = title.between(name + " ", ""), !window.allSatisfy(\.isWhitespace) else { return nil }
        self.init(provider: provider, windowName: String(window), fact: fact)
    }

    public var wireTitle: String { "\(providerName) \(windowName)" }

    public var wireBody: String { fact.wireText }
}

private extension AlertMessage.Fact {
    init?(wireText: String) {
        guard let fact = Self.pace(wireText) ?? Self.used(wireText) ?? Self.reset(wireText),
              fact.wireText == wireText
        else { return nil }
        self = fact
    }

    var wireText: String {
        switch self {
        case .aheadOfPace(let percent, nil): "\(percent)% ahead of pace"
        case let .aheadOfPace(percent, duration?): "\(percent)% ahead of pace — runs out in \(duration.wireText)"
        case let .runsOutEarly(duration): "Runs out \(duration.wireText) before the reset"
        case let .usedUp(duration): "Used up — resets in \(duration.wireText)"
        case .used(let percent, nil): "\(percent)% used — resetting…"
        case let .used(percent, duration?): "\(percent)% used — resets in \(duration.wireText)"
        case .resetNewWindow: "Reset — a new window is available"
        case let .resetAvailable(duration): "Reset — \(duration.wireText) available"
        case let .resetHours(hours): "Reset — \(hours) \(hours == 1 ? "hour" : "hours") available"
        }
    }

    static func pace(_ text: String) -> Self? {
        if let duration = text.between("Runs out ", " before the reset") {
            return AlertDuration(wireText: duration).map { .runsOutEarly(by: $0) }
        }
        if let percent = text.between("", "% ahead of pace") {
            return percent.count(atLeast: 0).map { .aheadOfPace(percent: $0, runsOutIn: nil) }
        }
        guard let (percent, duration) = text.percentAndDuration("% ahead of pace — runs out in ") else { return nil }
        return .aheadOfPace(percent: percent, runsOutIn: duration)
    }

    static func used(_ text: String) -> Self? {
        if let duration = text.between("Used up — resets in ", "") {
            return AlertDuration(wireText: duration).map { .usedUp(resetsIn: $0) }
        }
        if let percent = text.between("", "% used — resetting…") {
            return percent.count(atLeast: 0).map { .used(percent: $0, resetsIn: nil) }
        }
        guard let (percent, duration) = text.percentAndDuration("% used — resets in ") else { return nil }
        return .used(percent: percent, resetsIn: duration)
    }

    static func reset(_ text: String) -> Self? {
        if text == Self.resetNewWindow.wireText { return .resetNewWindow }
        guard let value = text.between("Reset — ", " available") else { return nil }
        if let hours = (value.between("", " hours") ?? value.between("", " hour")).flatMap({ $0.count(atLeast: 1) }) {
            return .resetHours(hours)
        }
        return AlertDuration(wireText: value).map { .resetAvailable($0) }
    }
}

private extension StringProtocol where SubSequence == Substring {
    func between(_ prefix: String, _ suffix: String) -> Substring? {
        guard count >= prefix.count + suffix.count, hasPrefix(prefix), hasSuffix(suffix) else { return nil }
        return dropFirst(prefix.count).dropLast(suffix.count)
    }

    func count(atLeast minimum: Int) -> Int? {
        Int(self).flatMap { $0 >= minimum ? $0 : nil }
    }

    func percentAndDuration(_ separator: String) -> (Int, AlertDuration)? {
        guard let range = range(of: separator),
              let percent = self[..<range.lowerBound].count(atLeast: 0),
              let duration = AlertDuration(wireText: self[range.upperBound...])
        else { return nil }
        return (percent, duration)
    }
}
