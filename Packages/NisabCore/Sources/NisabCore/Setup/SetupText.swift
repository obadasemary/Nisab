import Foundation

public struct SetupText: Equatable, Sendable {
    private let resource: LocalizedStringResource

    private init(_ resource: LocalizedStringResource) {
        self.resource = resource
    }

    public func text(locale: Locale = DisplayLocale.current) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }
}

extension SetupText {
    public static let moveToApplications = Self(LocalizedStringResource("Move Nisab Bridge to your Applications folder", bundle: .core))
    public static let moveAndReopen = Self(LocalizedStringResource("Move and reopen", bundle: .core))
    public static let signInToICloud = Self(LocalizedStringResource("Sign in to iCloud on this Mac, with the same account as your iPhone", bundle: .core))
    public static let iCloudUnavailable = Self(LocalizedStringResource("iCloud could not be checked. Check your internet connection", bundle: .core))
    public static let openSystemSettings = Self(LocalizedStringResource("Open System Settings", bundle: .core))
    public static let codexBarIntroduction = Self(LocalizedStringResource("NisabBridge reads your limits from CodexBar, a free app", bundle: .core))
    public static let installCodexBar = Self(LocalizedStringResource("Install CodexBar", bundle: .core))
    public static let tryAgain = Self(LocalizedStringResource("Try again", bundle: .core))
    public static let signInToCodexOnThisMac = Self(LocalizedStringResource("Open Codex on this Mac and sign in", bundle: .core))
    public static let checkAgain = Self(LocalizedStringResource("Check again", bundle: .core))
    public static let codexBarUnavailable = Self(LocalizedStringResource("Open the copy of CodexBar already on this Mac, then check again", bundle: .core))
    public static let codexBarInstallFailed = Self(LocalizedStringResource("NisabBridge couldn’t install CodexBar. Try again.", bundle: .core))
    public static let codexReadingUnavailable = Self(LocalizedStringResource("NisabBridge couldn’t read your Codex limits yet", bundle: .core))
    public static let moveFailed = Self(LocalizedStringResource("NisabBridge couldn’t move to Applications", bundle: .core))
    public static let moveBlocked = Self(LocalizedStringResource("An item named NisabBridge already exists in Applications", bundle: .core))
    public static let quitOlderBridge = Self(LocalizedStringResource("Close the older Nisab Bridge, then try again", bundle: .core))
    public static let restoreBridgeFailed = Self(LocalizedStringResource("NisabBridge couldn’t put the older copy back. Try again to install this one.", bundle: .core))
    public static let macSetupTitle = Self(LocalizedStringResource("Set up Nisab Bridge", bundle: .core))
    public static let applicationsStep = Self(LocalizedStringResource("Applications", bundle: .core, comment: "Setup step: the app is in the Applications folder"))
    public static let stepDone = Self(LocalizedStringResource("Done", bundle: .core, comment: "State of a setup step"))
    public static let stepWaiting = Self(LocalizedStringResource("Waiting", bundle: .core, comment: "State of a setup step"))
    public static let stepMoving = Self(LocalizedStringResource("Moving", bundle: .core, comment: "State of a setup step: the app is moving to Applications"))
    public static let stepChecking = Self(LocalizedStringResource("Checking", bundle: .core, comment: "State of a setup step"))
    public static let details = Self(LocalizedStringResource("Details", bundle: .core))
    public static let macSetupComplete = Self(LocalizedStringResource("Setup complete", bundle: .core))
    public static let codexBarAlreadyInstalled = Self(LocalizedStringResource("CodexBar is already installed", bundle: .core))
    public static let codexBarAlreadyInstalling = Self(LocalizedStringResource("CodexBar is already being installed", bundle: .core))
    public static let offline = Self(LocalizedStringResource("Check your internet connection and try again", bundle: .core))
    public static let downloadPageUnreadable = Self(LocalizedStringResource("CodexBar's download page could not be read. Try again later", bundle: .core))
    public static let downloadNotVerified = Self(LocalizedStringResource("The download could not be verified, so nothing was installed", bundle: .core))
    public static let codexBarNotSaved = Self(LocalizedStringResource("NisabBridge could not save CodexBar in Applications", bundle: .core))
}
