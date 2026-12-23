//
//  DemoVideoTests.swift
//  AquaShieldUITests
//
//  A paced tour of the main features, for recording a demo video (not a check). Run it alone with the
//  AquaShieldDemo scheme, which keeps the screen recording in the result bundle.
//

import XCTest

final class DemoVideoTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    @MainActor
    func testDemoTour() {
        // 1. First launch: what the app asks for.
        let fresh = XCUIApplication()
        fresh.launchArguments = ["-uiTestReset", "-uiTestAppearance", "light"]
        fresh.launch()
        pause(2)
        if tap(fresh.buttons["onboarding.getStarted"]) { pause(2) }
        fresh.terminate()

        // 2. A home with a result over the limit (Demo Mode sample data).
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestReset", "-uiTestSkipOnboarding", "-uiTestDemo", "arsenicProblem",
                               "-uiTestAppearance", "light"]
        app.launch()
        pause(3)                                   // score dial fills in
        slowSwipe(app, up: true); pause(2.5)       // every contaminant vs its limit
        slowSwipe(app, up: true); pause(1.5)       // tiles
        slowSwipe(app, up: false); slowSwipe(app, up: false); pause(0.5)

        // 3. Alert → the plan.
        if tap(element(app, "dashboard.alerts")) { pause(1.5) }
        if tap(element(app, "dashboard.nextStep")) {
            pause(2.5)
            slowSwipe(app, up: true); pause(1.5)
            back(app)
        }

        // 4. One contaminant in detail.
        slowSwipe(app, up: true); pause(0.5)
        let arsenic = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Arsenic' AND identifier != 'dashboard.alerts'")).firstMatch
        if tap(arsenic) {
            pause(2.5)
            slowSwipe(app, up: true); pause(2)
            back(app)
        }

        // 5. Kitchen Water Health Score.
        slowSwipe(app, up: false); slowSwipe(app, up: false)
        if tap(element(app, "dashboard.score")) {
            pause(2.5)
            back(app)
        }

        // 6. Water: every result, history and trends.
        if tap(app.buttons["tab.water"]) { pause(2) }
        if tap(app.buttons["Trends"]) { pause(2.5) }
        tap(app.buttons["Latest"])

        // 7. Scan a lab report (the built-in sample).
        if tap(app.buttons["tab.scan"]) {
            pause(1.5)
            let sample = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'sample report'")).firstMatch
            if tap(sample) {
                pause(4)                           // reads it on the phone
                slowSwipe(app, up: true); pause(1.5)
            }
            app.swipeDown(velocity: .fast)
            app.swipeDown(velocity: .fast)
            pause(1)
        }

        // 8. Help and Learn.
        if tap(app.buttons["tab.help"]) { pause(2) }
        if tap(app.buttons["tab.learn"]) { pause(2) }
        if tap(app.buttons["tab.home"]) { pause(2) }
    }

    // MARK: Helpers

    private func pause(_ seconds: Double) {
        Thread.sleep(forTimeInterval: seconds)
    }

    @discardableResult @MainActor
    private func tap(_ element: XCUIElement) -> Bool {
        guard element.waitForExistence(timeout: 5), element.isHittable else { return false }
        element.tap()
        return true
    }

    @MainActor
    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    @MainActor
    private func back(_ app: XCUIApplication) {
        let back = app.navigationBars.buttons["BackButton"]
        if back.waitForExistence(timeout: 2) { back.tap() } else { app.navigationBars.buttons.firstMatch.tap() }
        pause(1)
    }

    /// A readable scroll, slower than the default swipe.
    @MainActor
    private func slowSwipe(_ app: XCUIApplication, up: Bool) {
        let window = app.windows.firstMatch
        let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.72 : 0.35))
        let to = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.35 : 0.72))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.1)
    }
}
