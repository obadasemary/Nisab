import Foundation
import Testing
@testable import NisabCore

struct SetupTextTests {
    static let samples: [(SetupText, String)] = [
        (.moveToApplications, "Move Nisab Bridge to your Applications folder"),
        (.moveAndReopen, "Move and reopen"),
        (.signInToICloud, "Sign in to iCloud on this Mac, with the same account as your iPhone"),
        (.iCloudUnavailable, "iCloud could not be checked. Check your internet connection"),
        (.openSystemSettings, "Open System Settings"),
        (.codexBarIntroduction, "Nisab reads your limits from CodexBar, a free app"),
        (.installCodexBar, "Install CodexBar"),
        (.tryAgain, "Try again"),
        (.signInToCodexOnThisMac, "Open Codex on this Mac and sign in"),
        (.checkAgain, "Check again"),
        (.codexBarUnavailable, "Open the copy of CodexBar already on this Mac, then check again"),
        (.codexBarInstallFailed, "Nisab couldn’t install CodexBar. Try again."),
        (.codexReadingUnavailable, "Nisab couldn’t read your Codex limits yet"),
        (.moveFailed, "NisabBridge couldn’t move to Applications"),
        (.moveBlocked, "An item named NisabBridge already exists in Applications"),
        (.quitOlderBridge, "Close the older Nisab Bridge, then try again"),
        (.restoreBridgeFailed, "Nisab couldn’t put the older copy back. Try again to install this one."),
        (.macSetupTitle, "Set up Nisab Bridge"),
        (.applicationsStep, "Applications"),
        (.stepDone, "Done"),
        (.stepWaiting, "Waiting"),
        (.stepMoving, "Moving"),
        (.stepChecking, "Checking"),
        (.details, "Details"),
        (.macSetupComplete, "Setup complete"),
        (.codexBarAlreadyInstalled, "CodexBar is already installed"),
        (.codexBarAlreadyInstalling, "CodexBar is already being installed"),
        (.offline, "Check your internet connection and try again"),
        (.downloadPageUnreadable, "CodexBar's download page could not be read. Try again later"),
        (.downloadNotVerified, "The download could not be verified, so nothing was installed"),
        (.codexBarNotSaved, "Nisab could not save CodexBar in Applications"),
    ]

    @Test(arguments: samples)
    func englishIsUnchanged(_ text: SetupText, _ english: String) {
        #expect(text.text(locale: Locale(identifier: "en_US")) == english)
    }

    @Test(arguments: samples)
    func arabicStartsWithAnArabicLetter(_ text: SetupText, _ english: String) {
        let arabic = text.text(locale: DisplayLocale.make(language: "ar", base: Locale(identifier: "ar_EG")))
        #expect(arabic.startsWithArabic, "\(english): \(arabic)")
    }
}
