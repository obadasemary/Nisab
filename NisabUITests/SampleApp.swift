import XCTest

enum Pose: String {
    case portrait, landscape
    case closed, open, half
    case openTall = "open-tall"
    case halfTall = "half-tall"

    @MainActor static var all: [Pose] {
        if XCUIDevice.shared.hinge != nil { return [.closed, .open, .openTall, .half, .halfTall] }
        return UIDevice.current.userInterfaceIdiom == .pad ? [.portrait, .landscape] : [.portrait]
    }

    var angle: CGFloat? {
        switch self {
        case .portrait, .landscape: nil
        case .closed: 0
        case .open, .openTall: .pi
        case .half, .halfTall: .pi * 0.6
        }
    }

    var orientation: UIDeviceOrientation {
        switch self {
        case .portrait, .closed, .open, .half: .portrait
        case .landscape, .openTall, .halfTall: .landscapeLeft
        }
    }
}

enum SampleTab: String, CaseIterable {
    case limits = "gauge.with.dots.needle.50percent"
    case cost = "dollarsign.circle"
    case alerts = "bell.badge"
    case settings = "gearshape"
}

struct SampleDataMissing: Error {}
struct SampleDataOutOfReach: Error, CustomStringConvertible {
    let description: String
}
struct LaunchArgumentsMissing: Error { let missing: [String] }

@MainActor
struct SampleApp {
    let app = XCUIApplication()

    init(language: String = "en", region: String = "US", largestText: Bool = false, arguments: [String] = []) throws {
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", "\(language)_\(region)"] + arguments
        if largestText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        XCUIDevice.shared.orientation = .portrait
        XCUIDevice.shared.hinge?.angle = 0
        try launch()
        let start = app.buttons["sampleData"].firstMatch
        guard reportSlowWait("Waiting for the sample data button", { start.waitForExistence(timeout: 180) }) else { throw SampleDataMissing() }
        for _ in 0..<30 where start.frame.isEmpty || start.frame.isInfinite { sleep(1) }
        try scroll(to: start)
        start.tap()
        guard reportSlowWait("Opening the sample data", { start.waitForNonExistence(timeout: 60) }) else { throw SampleDataMissing() }
    }

    private func scroll(to button: XCUIElement) throws {
        var swipes = 0
        var swipesWithoutMoving = 0
        while !isFullyVisible(button) {
            guard swipes < 12, swipesWithoutMoving < 2 else {
                throw SampleDataOutOfReach(
                    description: "The sample data button is at \(button.frame) after \(swipes) swipes, "
                        + "but must end above \(visibleBottom); the last \(swipesWithoutMoving) swipes did not move it"
                )
            }
            let before = button.frame
            app.swipeUp()
            swipes += 1
            swipesWithoutMoving = button.frame == before ? swipesWithoutMoving + 1 : 0
        }
    }

    private func isFullyVisible(_ button: XCUIElement) -> Bool {
        button.isHittable && button.frame.maxY <= visibleBottom
    }

    private var visibleBottom: CGFloat {
        let screen = app.frame
        let tabBar = app.tabBars.firstMatch
        guard tabBar.exists, !tabBar.frame.isEmpty, tabBar.frame.minY > screen.midY else { return screen.maxY }
        return tabBar.frame.minY
    }

    private func launch() throws {
        app.launch()
        guard let missing = missingArguments(), !missing.isEmpty else { return }
        report(.warning, "Started Nisab again: it was launched without \(missing.joined(separator: " "))")
        app.terminate()
        app.launch()
        if let missing = missingArguments(), !missing.isEmpty { throw LaunchArgumentsMissing(missing: missing) }
    }

    private func missingArguments() -> [String]? {
        guard let arguments = LaunchedArguments(of: app) else {
            report(.warning, "Could not read the launch arguments of Nisab, so it was not started again")
            return nil
        }
        return arguments.missing(from: app.launchArguments)
    }

    func set(_ pose: Pose) {
        XCUIDevice.shared.orientation = pose.orientation
        if let angle = pose.angle { XCUIDevice.shared.hinge?.angle = angle }
        sleep(8)
    }

    func show(_ tab: SampleTab) {
        let button = app.buttons[tab.rawValue].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 30), "No \(tab) tab")
        button.tap()
        sleep(3)
    }
}

enum ReportKind: String {
    case warning, timing
}

@MainActor
func report(_ kind: ReportKind, _ text: String) {
    XCTContext.runActivity(named: text) { activity in
        let attachment = XCTAttachment(string: text)
        attachment.name = kind.rawValue
        attachment.lifetime = .keepAlways
        activity.add(attachment)
    }
}

@MainActor
func reportSlowWait(_ what: String, _ wait: () -> Bool) -> Bool {
    let start = Date.now
    let succeeded = wait()
    let seconds = Date.now.timeIntervalSince(start)
    if seconds > 15 { report(.warning, "\(what) took \(Int(seconds.rounded())) s\(succeeded ? "" : " and did not succeed")") }
    return succeeded
}

extension XCUIApplication {
    @MainActor static var springboard: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.springboard") }
    @MainActor static var isNotificationScreenOpen: Bool { springboard.descendants(matching: .any)["lockscreen-date-view"].firstMatch.exists }

    @MainActor func isHomeScreenShown() -> Bool {
        let end = Date.now + 15
        var problem: String
        repeat {
            let isOpen = Self.isNotificationScreenOpen
            if !isOpen, state != .runningForeground { return true }
            problem = isOpen ? "Home did not close the notification screen" : "Home did not leave Nisab"
            usleep(500_000)
        } while Date.now < end
        if XCUIDevice.shared.hinge != nil {
            report(.warning, "\(problem), so there are no Dynamic Island pictures")
        } else {
            XCTFail(problem)
        }
        return false
    }
}

extension XCTestCase {
    @MainActor func keep(_ attachment: XCTAttachment, name: String) {
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor func keepPicture(of app: XCUIApplication, name: String) {
        keep(XCTAttachment(screenshot: app.screenshot(), quality: .original), name: name)
        keep(XCTAttachment(string: app.debugDescription), name: "\(name)-elements")
    }
}
