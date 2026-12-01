// 0607MapArrowsUITests.swift
//
// #0607 (umbrella #0605, guide §11 decision 50): with the map focused, →
// selects the nearest commit in the next lane to the right and ← the one
// to the left; at the edge nothing happens; the new selection scrolls into
// view and the bubble (#0606) follows it. Run once in Light and once in
// Dark (a second launch in one session opens no window, so each appearance
// is its own class and VM run); Dark is the app's `-uiTestDarkAppearance`
// launch flag (SwitchyardApp.init, #0606).

import XCTest

class Spike0607MapArrowsSupport: XCTestCase {
    @MainActor
    func checkArrows(dark: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UITestMapFixture.repositoryPath, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 60), "the app opened no window")

        let subject = app.staticTexts["map-bubble-subject"]
        app.selectHistoryRow(subject: UITestMapFixture.mainTip)
        XCTAssertTrue(subject.waitForExistence(timeout: 10), "selecting main's tip showed no bubble")
        XCTAssertEqual(text(subject), UITestMapFixture.mainTip)

        // ← at the left edge: map-main is lane 0, so nothing moves.
        app.typeKey(.leftArrow, modifierFlags: [])
        XCTAssertEqual(text(subject), UITestMapFixture.mainTip, "← at the left edge changed the bubble")
        // → lands on the same row in lane 1.
        app.typeKey(.rightArrow, modifierFlags: [])
        XCTAssertTrue(waitForSubject(subject, UITestMapFixture.nearTip),
                      "← then → from main's tip reads “\(text(subject))”, not \(UITestMapFixture.nearTip)")
        app.keepScreenshot("0607-right-\(dark ? "dark" : "light")", in: self)

        // ← comes back to main's tip.
        app.typeKey(.leftArrow, modifierFlags: [])
        XCTAssertTrue(waitForSubject(subject, UITestMapFixture.mainTip),
                      "← from \(UITestMapFixture.nearTip) reads “\(text(subject))”, not \(UITestMapFixture.mainTip)")

        // Nearest by row: feature-near's lowest commit is row 1; lane 0 has
        // main's tip on row 0 and map main 11 on row 2 -- a tie the upper
        // row wins.
        app.typeKey(.rightArrow, modifierFlags: [])
        XCTAssertTrue(waitForSubject(subject, UITestMapFixture.nearTip), "→ did not return to feature-near")
        app.typeKey(.downArrow, modifierFlags: [])
        XCTAssertTrue(waitForSubject(subject, UITestMapFixture.nearLowest), "↓ did not reach feature-near's lowest")
        app.typeKey(.leftArrow, modifierFlags: [])
        XCTAssertTrue(waitForSubject(subject, UITestMapFixture.mainTip),
                      "← from \(UITestMapFixture.nearLowest) reads “\(text(subject))”, not the upper of the tie")

        // Scrolls into view: walk right across the 24 one-commit lanes to
        // feature-mid's tip, which starts off screen (#0415's fixture is
        // wider than the pane).
        let mid = app.historyRows(containing: UITestMapFixture.midTip).firstMatch
        XCTAssertTrue(mid.waitForExistence(timeout: 10), "no node for \(UITestMapFixture.midTip)")
        XCTAssertFalse(mid.isHittable, "\(UITestMapFixture.midTip) is already on screen -- the fixture is too narrow")
        for _ in 0..<26 { app.typeKey(.rightArrow, modifierFlags: []) }
        XCTAssertTrue(waitForSubject(subject, UITestMapFixture.midTip),
                      "26 × → from main's tip reads “\(text(subject))”, not \(UITestMapFixture.midTip)")
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline, !mid.isHittable { usleep(200_000) }
        XCTAssertTrue(mid.isHittable, "→ selected \(UITestMapFixture.midTip) but did not scroll it into view")
        XCTAssertTrue(subject.isHittable, "the bubble did not follow the selection into view")
        app.keepScreenshot("0607-scrolled-\(dark ? "dark" : "light")", in: self)
    }

    /// Waits until the bubble's subject reads `expected`.
    @MainActor
    func waitForSubject(_ subject: XCUIElement, _ expected: String) -> Bool {
        let matches = NSPredicate { _, _ in self.text(subject) == expected }
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: matches, object: nil)],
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

final class Spike0607MapArrowsLightUITests: Spike0607MapArrowsSupport {
    @MainActor
    func testArrowsCrossLanesInLight() { checkArrows(dark: false) }
}

final class Spike0607MapArrowsDarkUITests: Spike0607MapArrowsSupport {
    @MainActor
    func testArrowsCrossLanesInDark() { checkArrows(dark: true) }
}
