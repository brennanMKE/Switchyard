// 0608QuickViewUITests.swift
//
// #0608 (umbrella #0605, guide §11 decision 50): Space on the map shows the
// selected commit's Quick View -- message, files and diffs -- in the main
// window; ↓ steps to the next commit in the lane while it is open; Esc and
// Space return to the map with the selection kept; the bubble's Quick View
// button opens it too. Light and Dark are separate classes (a second launch
// in one session opens no window); Dark is `-uiTestDarkAppearance` (#0606).

import XCTest

class Spike0608QuickViewSupport: XCTestCase {
    @MainActor
    func checkQuickView(dark: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UITestMapFixture.repositoryPath, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 60), "the app opened no window")
        let appearance = dark ? "dark" : "light"

        let bubble = app.staticTexts["map-bubble-subject"]
        let quick = app.staticTexts["quick-view-subject"]
        app.selectHistoryRow(subject: UITestMapFixture.mainTip)
        XCTAssertTrue(bubble.waitForExistence(timeout: 10), "selecting main's tip showed no bubble")
        XCTAssertFalse(quick.exists, "Quick View showed before Space")

        // Space opens Quick View on the selection.
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(quick.waitForExistence(timeout: 10), "Space showed no Quick View")
        XCTAssertEqual(text(quick), UITestMapFixture.mainTip)
        XCTAssertTrue(app.windows.firstMatch.buttons["quick-view-close"].exists, "Quick View has no Map button")
        app.keepScreenshot("0608-quick-view-\(appearance)", in: self)

        // ↓ steps to the next commit in main's lane: map main 11 (row 2).
        app.typeKey(.downArrow, modifierFlags: [])
        XCTAssertTrue(waitForText(quick, UITestMapFixture.nearFork),
                      "↓ in Quick View reads “\(text(quick))”, not \(UITestMapFixture.nearFork)")
        app.keepScreenshot("0608-quick-view-stepped-\(appearance)", in: self)

        // Esc returns to the map with the stepped selection kept.
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(waitForGone(quick), "Esc did not leave Quick View")
        XCTAssertTrue(waitForText(bubble, UITestMapFixture.nearFork),
                      "back on the map the bubble reads “\(text(bubble))”, not \(UITestMapFixture.nearFork)")

        // ↑ on the map still works (it has focus back), then Space opens and
        // Space closes.
        app.typeKey(.upArrow, modifierFlags: [])
        XCTAssertTrue(waitForText(bubble, UITestMapFixture.mainTip), "↑ after Quick View did not move the map")
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(waitForText(quick, UITestMapFixture.mainTip), "Space did not reopen Quick View")
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(waitForGone(quick), "a second Space did not leave Quick View")

        // The bubble's Quick View button opens it in the window too.
        let button = app.windows.firstMatch.buttons["map-bubble-quickView"]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "the bubble has no Quick View button")
        button.click()
        XCTAssertTrue(waitForText(quick, UITestMapFixture.mainTip), "the bubble's Quick View showed nothing")
        XCTAssertEqual(app.windows.count, 1, "Quick View opened a window")
        app.windows.firstMatch.buttons["quick-view-close"].click()
        XCTAssertTrue(waitForGone(quick), "the Map button did not leave Quick View")
        XCTAssertTrue(waitForText(bubble, UITestMapFixture.mainTip), "the selection was lost")
    }

    @MainActor
    func waitForText(_ element: XCUIElement, _ expected: String) -> Bool {
        let matches = NSPredicate { _, _ in self.text(element) == expected }
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: matches, object: nil)],
                                timeout: 10) == .completed
    }

    @MainActor
    func waitForGone(_ element: XCUIElement) -> Bool {
        let gone = NSPredicate { _, _ in !element.exists }
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: gone, object: nil)],
                                timeout: 10) == .completed
    }

    /// A static text's string: macOS puts it in `value` or `label`.
    @MainActor
    func text(_ element: XCUIElement) -> String {
        guard element.exists else { return "" }
        if let value = element.value as? String, !value.isEmpty { return value }
        return element.label
    }
}

final class Spike0608QuickViewLightUITests: Spike0608QuickViewSupport {
    @MainActor
    func testSpaceShowsQuickViewInLight() { checkQuickView(dark: false) }
}

final class Spike0608QuickViewDarkUITests: Spike0608QuickViewSupport {
    @MainActor
    func testSpaceShowsQuickViewInDark() { checkQuickView(dark: true) }
}
