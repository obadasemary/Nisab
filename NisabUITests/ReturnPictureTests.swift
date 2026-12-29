import XCTest

@MainActor
final class ReturnPictureTests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    func testOnTime() throws {
        try takePictures(name: "on-time", seconds: 12, stops: true)
    }

    func testLate() throws {
        try takePictures(name: "late", seconds: -1_200, stops: true)
    }

    func testBesideThreeProviders() throws {
        try takePictures(name: "beside-3", seconds: 12, stops: false)
    }

    func testBesideFiveProvidersStaysForHalfAMinute() throws {
        try takePictures(name: "beside-5", seconds: 12, stops: false, count: 5, wait: 32)
    }

    private var locale: Locale { Locale(identifier: Locale.preferredLanguages.first ?? "en-US") }
    private var language: String { locale.language.languageCode?.identifier ?? "en" }

    private func card(isLate: Bool) -> XCUIElement {
        let texts = isLate ? ["Back since", "عاد منذ"] : ["should be back", "يُفترض أنه عاد"]
        return springboard.descendants(matching: .any)
            .matching(NSCompoundPredicate(andPredicateWithSubpredicates: [
                NSPredicate(format: "label CONTAINS 'Codex'"),
                NSCompoundPredicate(orPredicateWithSubpredicates: texts.map { NSPredicate(format: "label CONTAINS %@", $0) })
            ])).firstMatch
    }

    private func takePictures(name: String, seconds: Int, stops: Bool, count: Int = 3, wait: UInt32 = 4) throws {
        let app = try SampleApp(
            language: language, region: locale.region?.identifier ?? "US",
            arguments: ["-NisabFollowPreview", "-NisabReturnPreview", "\(seconds)"] + (count > 3 ? ["-NisabFiveSampleProviders"] : [])
        ).app
        let button = app.buttons["follow"].firstMatch
        XCTAssertTrue(reportSlowWait("Showing the Follow button") { button.waitForExistence(timeout: 30) }, "No Follow button")
        button.tap()
        let start = app.buttons["startFollowing"].firstMatch
        XCTAssertTrue(reportSlowWait("Showing the Follow sheet") { start.waitForExistence(timeout: 30) }, "No sheet")
        for _ in 3..<count { app.buttons["addFollowed"].firstMatch.tap() }
        start.tap()
        XCTAssertTrue(start.waitForNonExistence(timeout: 30), "Following did not start")
        if stops {
            button.tap()
            let stop = app.buttons["stopFollowing"].firstMatch
            XCTAssertTrue(stop.waitForExistence(timeout: 30), "No Stop button")
            stop.tap()
            sleep(1)
        }
        XCUIDevice.shared.press(.home)
        let isHome = app.isHomeScreenShown()
        sleep(14 + wait)

        let title = "return-\(language)-\(name)"
        if isHome, UIDevice.current.userInterfaceIdiom == .phone {
            keepScreen(name: "\(title)-island")
            springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.03)).press(forDuration: 1.5)
            sleep(2)
            keepScreen(name: "\(title)-expanded")
            XCUIDevice.shared.press(.home)
            sleep(2)
        }
        if !stops {
            let followed = springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '42' AND label CONTAINS 'Codex'")).firstMatch
            guard reportSlowWait("Showing the followed activity", { openNotificationCenter(toFind: followed) }) else {
                return XCTFail("The followed activity is gone")
            }
            keepScreen(name: "\(title)-stack")
            keep(XCTAttachment(string: springboard.debugDescription), name: "\(title)-stack-elements")
            followed.tap()
            sleep(2)
            guard XCUIApplication.isNotificationScreenOpen else {
                return XCTFail("There is no return behind the followed activity, so the tap opened Nisab")
            }
        }
        let card = card(isLate: seconds < 0)
        let isShown = reportSlowWait("Showing the return") { stops ? openNotificationCenter(toFind: card) : card.waitForExistence(timeout: 90) }
        let answers = springboard.buttons.matching(identifier: "swipe-action-button-identifier")
        for _ in 0..<2 where answers.count == 2 {
            answers.element(boundBy: 1).tap()
            sleep(2)
        }
        keepScreen(name: "\(title)-notifications")
        keep(XCTAttachment(string: springboard.debugDescription), name: "\(title)-notifications-elements")
        XCTAssertTrue(isShown, "The return is gone")
        XCUIDevice.shared.press(.home)
    }

    private func openNotificationCenter(toFind element: XCUIElement) -> Bool {
        for _ in 0..<3 {
            springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.001))
                .press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.8)))
            if element.waitForExistence(timeout: 30) {
                sleep(2)
                return true
            }
        }
        return false
    }

    private func keepScreen(name: String) {
        keep(XCTAttachment(screenshot: XCUIScreen.main.screenshot(), quality: .original), name: name)
    }
}
