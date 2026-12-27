import XCTest

@MainActor
final class FoldingTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = true
        try XCTSkipIf(XCUIDevice.shared.hinge == nil, "This device doesn't fold")
    }

    func testNothingToTapLandsOnTheFold() throws {
        try checkFold(SampleApp(), name: "fold-en")
    }

    func testNothingToTapLandsOnTheFoldInArabic() throws {
        try checkFold(SampleApp(language: "ar", region: "EG"), name: "fold-ar")
    }

    func testNothingToTapLandsOnTheFoldWithTheLargestText() throws {
        try checkFold(SampleApp(largestText: true), name: "fold-large")
    }

    func testAChosenProviderStays() throws {
        let sample = try SampleApp()
        open("Claude", in: sample)
        for pose in [Pose.open, .half, .openTall, .closed] {
            sample.set(pose)
            XCTAssertTrue(sample.app.navigationBars["Claude"].exists, "\(pose)")
        }
        sample.app.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(sample.app.navigationBars["Limits"].waitForExistence(timeout: 10))
    }

    func testASwipedProviderStays() throws {
        let sample = try SampleApp()
        open("Codex", in: sample)
        sample.app.swipeLeft()
        XCTAssertTrue(sample.app.navigationBars["Claude"].waitForExistence(timeout: 10))
        for pose in [Pose.open, .closed] {
            sample.set(pose)
            XCTAssertTrue(sample.app.navigationBars["Claude"].exists, "\(pose)")
        }
    }

    func testScrolledDetailsStay() throws {
        let sample = try SampleApp()
        open("Codex", in: sample)
        let header = sample.app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Updated'"))
        XCTAssertTrue(header.firstMatch.isHittable)
        sample.app.swipeUp()
        sample.app.swipeUp()
        sleep(3)
        keepPicture(of: sample.app, name: "scrolled-1-closed")
        XCTAssertFalse(header.allElementsBoundByIndex.contains { $0.isHittable })
        sample.set(.open)
        keepPicture(of: sample.app, name: "scrolled-2-open")
        let middle = sample.app.windows.firstMatch.frame.midX
        XCTAssertFalse(header.allElementsBoundByIndex.contains { $0.isHittable && $0.frame.minX > middle - 200 })
        sample.set(.closed)
        keepPicture(of: sample.app, name: "scrolled-3-closed")
        XCTAssertFalse(header.allElementsBoundByIndex.contains { $0.isHittable })
    }

    func testTheCalendarFormStays() throws {
        let sample = try SampleApp()
        open("Codex", in: sample)
        let button = sample.app.buttons["Add to Calendar"].firstMatch
        for _ in 0..<10 where !(button.exists && button.isHittable) { sample.app.swipeUp() }
        button.tap()
        let title = sample.app.textViews["title-field"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 30))
        title.tap()
        title.typeText(" kept")
        for (index, pose) in [Pose.closed, .open, .half, .closed].enumerated() {
            sample.set(pose)
            keepPicture(of: sample.app, name: "calendar-\(index + 1)-\(pose.rawValue)")
            XCTAssertTrue((title.value as? String)?.contains("kept") == true, "\(pose)")
        }
    }

    func testTheLimitsShareSheetClosesWhenItsButtonMoves() throws {
        let sample = try SampleApp()
        let sheet = share(in: sample)
        for (index, pose) in [Pose.open, .closed].enumerated() {
            sample.set(pose)
            keepPicture(of: sample.app, name: "share-limits-\(index + 1)-\(pose.rawValue)")
            XCTAssertFalse(sheet.exists, "\(pose)")
            share(in: sample)
            keepPicture(of: sample.app, name: "share-limits-\(index + 1)-\(pose.rawValue)-again")
        }
    }

    func testTheLimitsShareSheetSurvivesTheFold() throws {
        let sample = try SampleApp()
        sample.set(.open)
        share(in: sample)
        for (index, pose) in [Pose.half, .open, .openTall].enumerated() {
            sample.set(pose)
            keepPicture(of: sample.app, name: "share-fold-\(index + 1)-\(pose.rawValue)")
            XCTAssertEqual(sample.app.state, .runningForeground, "\(pose)")
        }
    }

    func testTheCostShareSheetSurvivesFolding() throws {
        let sample = try SampleApp()
        sample.show(.cost)
        share(in: sample)
        for (index, pose) in [Pose.open, .half, .closed].enumerated() {
            sample.set(pose)
            keepPicture(of: sample.app, name: "share-cost-\(index + 1)-\(pose.rawValue)")
            XCTAssertEqual(sample.app.state, .runningForeground, "\(pose)")
        }
    }

    @discardableResult
    private func share(in sample: SampleApp) -> XCUIElement {
        sample.app.buttons["Share"].firstMatch.tap()
        let sheet = sample.app.otherElements["ActivityListView"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 30))
        return sheet
    }

    private func open(_ provider: String, in sample: SampleApp) {
        sample.app.buttons.matching(NSPredicate(format: "label CONTAINS %@", provider)).firstMatch.tap()
        XCTAssertTrue(sample.app.navigationBars[provider].waitForExistence(timeout: 10))
    }

    private func checkFold(_ sample: SampleApp, name: String) {
        sample.set(.half)
        let app = sample.app
        let panes: [(SampleTab, XCUIElementQuery, Int)] = [
            (.limits, app.scrollViews, 2), (.alerts, app.collectionViews, 1), (.cost, app.segmentedControls, 2),
        ]
        for (tab, query, count) in panes {
            sample.show(tab)
            keepPicture(of: app, name: "\(name)-\(tab)")
            let frames = query.allElementsBoundByIndex.prefix(count).map(\.frame)
            XCTAssertEqual(frames.count, count, "\(tab)")
            let middle = app.windows.firstMatch.frame.midX
            let fold = (middle - 19)...(middle + 19)
            for frame in frames {
                XCTAssertTrue(frame.maxX <= fold.lowerBound || frame.minX >= fold.upperBound, "\(tab): \(frame) crosses \(fold)")
            }
        }
    }
}
