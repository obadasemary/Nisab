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
        follow(3, in: app, name: "follow-stop")
        XCUIDevice.shared.press(.home)
        app.terminate()
        XCTAssertEqual(app.state, .notRunning)
        openNotificationCenter()
        XCTAssertTrue(activity.waitForExistence(timeout: 15), "The Live Activity ended with the app")

        let labels = ["Stop Following", "إيقاف المتابعة", "Nicht mehr verfolgen"]
        springboard.buttons.matching(NSPredicate(format: "label IN %@", labels)).firstMatch.tap()

        XCTAssertTrue(activity.waitForNonExistence(timeout: 30), "Stop did not remove the Live Activity")
        XCUIDevice.shared.press(.home)
    }

    private var locale: Locale { Locale(identifier: Locale.preferredLanguages.first ?? "en-US") }
    private var language: String { locale.language.languageCode?.identifier ?? "en" }
    private var activity: XCUIElement { springboard.staticTexts["Codex"].firstMatch }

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

    private func takePictures(count: Int) throws {
        let size = UIApplication.shared.preferredContentSizeCategory > .large ? "large" : "default"
        let name = "follow-\(language)-\(size)-\(count)"
        follow(count, in: try launch(count: count).app, name: name)

        XCUIDevice.shared.press(.home)
        sleep(4)
        if UIDevice.current.userInterfaceIdiom == .phone {
            keepScreen(name: "\(name)-island")
            springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.03)).press(forDuration: 1.5)
            sleep(2)
            keepScreen(name: "\(name)-expanded")
            XCUIDevice.shared.press(.home)
            sleep(2)
        }
        openNotificationCenter()
        let isShown = activity.waitForExistence(timeout: 15)
        keepScreen(name: "\(name)-notifications")
        XCTAssertTrue(isShown, "The Live Activity is gone")
        keep(XCTAttachment(string: springboard.debugDescription), name: "\(name)-notifications-elements")
        XCUIDevice.shared.press(.home)
    }

    private func follow(_ count: Int, in app: XCUIApplication, name: String) {
        let button = app.buttons["follow"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 30), "No Follow button")
        button.tap()
        let start = app.buttons["startFollowing"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 30), "No sheet")
        for _ in 3..<count { app.buttons["addFollowed"].firstMatch.tap() }
        sleep(2)
        keepPicture(of: app, name: "\(name)-sheet")
        for provider in ["Codex", "Claude", "Cursor", "Gemini", "Antigravity"].prefix(count) {
            let removable = NSPredicate(format: "label CONTAINS %@ AND label != %@", provider, provider)
            XCTAssertTrue(app.staticTexts.matching(removable).firstMatch.exists, "\(provider) has no remove control")
        }
        start.tap()
        XCTAssertTrue(start.waitForNonExistence(timeout: 30), "Following did not start")
        sleep(2)
        keepPicture(of: app, name: "\(name)-button")
    }

    private func keepScreen(name: String) {
        keep(XCTAttachment(screenshot: XCUIScreen.main.screenshot(), quality: .original), name: name)
    }
}
