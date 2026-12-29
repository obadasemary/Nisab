import XCTest

@MainActor
final class FollowPictureTests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    func testThreeProviders() throws {
        try takePictures(count: 3)
    }

    func testFiveProviders() throws {
        try takePictures(count: 5)
    }

    func testStopWorksWhenTheAppIsNotRunning() throws {
        let app = try launch(count: 3).app
        let followed = follow(3, in: app, name: "follow-stop")
        XCUIDevice.shared.press(.home)
        app.terminate()
        XCTAssertEqual(app.state, .notRunning)
        openNotificationCenter()
        guard waitForActivity(since: followed) else { return XCTFail("The Live Activity is not there after Nisab was closed") }
        XCTAssertEqual(app.state, .notRunning, "Nisab started before Stop was tapped")

        let waits: [TimeInterval] = [30, 180, 60]
        let ran = waits.enumerated().contains { index, wait in
            if index > 0 { report(.warning, "Tapped Stop again: iOS did not start Nisab within \(Int(waits[index - 1])) s of tap \(index)") }
            return stop(app, startTimeout: wait)
        }
        XCTAssertTrue(ran, "iOS did not start Nisab after \(waits.count) taps on Stop")
        XCUIDevice.shared.press(.home)
    }

    private var locale: Locale { Locale(identifier: Locale.preferredLanguages.first ?? "en-US") }
    private var language: String { locale.language.languageCode?.identifier ?? "en" }
    private var activity: XCUIElement { springboard.staticTexts["Codex"].firstMatch }
    private var lockScreen: XCUIElement { springboard.descendants(matching: .any)["lockscreen-date-view"].firstMatch }

    private func launch(count: Int) throws -> SampleApp {
        try SampleApp(
            language: language, region: locale.region?.identifier ?? "US",
            arguments: ["-NisabFollowPreview"] + (count > 3 ? ["-NisabFiveSampleProviders"] : [])
        )
    }

    private func openNotificationCenter() {
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.001))
            .press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.8)))
        sleep(3)
    }

    private func waitForActivity(since followed: Date) -> Bool {
        let isShown = reportSlowWait("Showing the Live Activity") { activity.waitForExistence(timeout: 90) }
        let seconds = Int(Date.now.timeIntervalSince(followed).rounded())
        report(.timing, isShown ? "Live Activity seen \(seconds) s after Start" : "No Live Activity \(seconds) s after Start")
        return isShown
    }

    private func stop(_ app: XCUIApplication, startTimeout: TimeInterval) -> Bool {
        let labels = ["Stop Following", "إيقاف المتابعة", "Nicht mehr verfolgen"]
        springboard.buttons.matching(NSPredicate(format: "label IN %@", labels)).firstMatch.tap()
        let tapped = Date.now
        var started: Date?
        while true {
            if started == nil, app.state != .notRunning { started = .now }
            let seconds = Int(Date.now.timeIntervalSince(tapped).rounded())
            if !activity.exists {
                let start = started.map { "Nisab started after \(Int($0.timeIntervalSince(tapped).rounded())) s" } ?? "Nisab was not seen running"
                report(started == nil || seconds > 15 ? .warning : .timing, "Stop removed the Live Activity after \(seconds) s; \(start)")
                return true
            }
            if let started, Date.now.timeIntervalSince(started) > 15 {
                XCTFail("Nisab ran after Stop, but the Live Activity is still there \(seconds) s after the tap")
                return true
            }
            if started == nil, Date.now.timeIntervalSince(tapped) > startTimeout { return false }
            usleep(200_000)
        }
    }

    private func takePictures(count: Int) throws {
        let size = UIApplication.shared.preferredContentSizeCategory > .large ? "large" : "default"
        let name = "follow-\(language)-\(size)-\(count)"
        let followed = follow(count, in: try launch(count: count).app, name: name)

        XCUIDevice.shared.press(.home)
        sleep(2)
        openNotificationCenter()
        let isShown = waitForActivity(since: followed)
        keepScreen(name: "\(name)-notifications")
        keep(XCTAttachment(string: springboard.debugDescription), name: "\(name)-notifications-elements")
        XCUIDevice.shared.press(.home)
        guard isShown else { return XCTFail("The Live Activity did not appear") }
        if lockScreen.waitForNonExistence(timeout: 15) {
            if UIDevice.current.userInterfaceIdiom == .phone { takeIslandPictures(name: name) }
            openNotificationCenter()
        } else if XCUIDevice.shared.hinge != nil {
            report(.warning, "Home did not close the notification screen, so there are no Dynamic Island pictures")
        } else {
            XCTFail("Home did not close the notification screen")
        }
        XCTAssertTrue(activity.waitForExistence(timeout: 15), "The Live Activity is gone")
        XCUIDevice.shared.press(.home)
    }

    private func takeIslandPictures(name: String) {
        sleep(4)
        keepScreen(name: "\(name)-island")
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.03)).press(forDuration: 1.5)
        sleep(2)
        keepScreen(name: "\(name)-expanded")
        XCUIDevice.shared.press(.home)
        sleep(2)
    }

    private func follow(_ count: Int, in app: XCUIApplication, name: String) -> Date {
        let button = app.buttons["follow"].firstMatch
        XCTAssertTrue(reportSlowWait("Showing the Follow button") { button.waitForExistence(timeout: 30) }, "No Follow button")
        button.tap()
        let start = app.buttons["startFollowing"].firstMatch
        XCTAssertTrue(reportSlowWait("Showing the Follow sheet") { start.waitForExistence(timeout: 30) }, "No sheet")
        for _ in 3..<count { app.buttons["addFollowed"].firstMatch.tap() }
        sleep(2)
        keepPicture(of: app, name: "\(name)-sheet")
        for provider in ["Codex", "Claude", "Cursor", "Gemini", "Antigravity"].prefix(count) {
            let removable = NSPredicate(format: "label CONTAINS %@ AND label != %@", provider, provider)
            XCTAssertTrue(app.staticTexts.matching(removable).firstMatch.exists, "\(provider) has no remove control")
        }
        start.tap()
        let followed = Date.now
        XCTAssertTrue(reportSlowWait("Closing the Follow sheet") { start.waitForNonExistence(timeout: 30) }, "Following did not start")
        sleep(2)
        keepPicture(of: app, name: "\(name)-button")
        return followed
    }

    private func keepScreen(name: String) {
        keep(XCTAttachment(screenshot: XCUIScreen.main.screenshot(), quality: .original), name: name)
    }
}
