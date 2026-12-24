import Foundation

public struct PhoneSetup: Equatable, Sendable {
    public enum Hint: Equatable, Sendable {
        case installBridge, installCodexBar, waitingForCodexBar, signInToCodex, waitingForFirstReading, none
    }

    public let macName: String?
    public let macFound: Bool
    public let codexBarReady: Bool
    public let firstReading: Bool
    public let hint: Hint

    public init(heartbeat: Heartbeat?, snapshot: UsageSnapshot?) {
        macName = heartbeat?.macName ?? snapshot?.macName
        macFound = heartbeat != nil || snapshot != nil
        let codexBarMissing = heartbeat?.lastError.map(HelperError.init(wireText:)) == .codexBarMissing
        codexBarReady = !codexBarMissing && (snapshot != nil || heartbeat?.cliVersion != nil)
        firstReading = codexBarReady && snapshot?.providers.contains { $0.error == nil } == true

        if !macFound {
            hint = .installBridge
        } else if codexBarMissing {
            hint = .installCodexBar
        } else if !codexBarReady {
            hint = .waitingForCodexBar
        } else if firstReading {
            hint = .none
        } else if snapshot?.providers.contains(where: { $0.error != nil }) == true {
            hint = .signInToCodex
        } else {
            hint = .waitingForFirstReading
        }
    }
}

extension PhoneSetup.Hint {
    public func text(locale: Locale = DisplayLocale.current) -> String {
        switch self {
        case .installBridge:
            String(localized: LocalizedStringResource("Install NisabBridge on your Mac. Use the same iCloud account on both devices.", locale: locale, bundle: .core))
        case .installCodexBar:
            String(localized: LocalizedStringResource("On your Mac, click Install CodexBar in NisabBridge.", locale: locale, bundle: .core))
        case .waitingForCodexBar:
            String(localized: LocalizedStringResource("Your Mac is connected. Waiting for CodexBar.", locale: locale, bundle: .core))
        case .signInToCodex:
            String(localized: LocalizedStringResource("Open Codex on your Mac and sign in.", locale: locale, bundle: .core))
        case .waitingForFirstReading:
            String(localized: LocalizedStringResource("Almost there. Waiting for the first reading.", locale: locale, bundle: .core))
        case .none:
            ""
        }
    }
}
