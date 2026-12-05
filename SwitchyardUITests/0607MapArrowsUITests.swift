// 0607MapArrowsUITests.swift
//
// #0607 (umbrella #0605, guide §11 decision 50): with the map focused, →
// selects the nearest commit in the next lane to the right and ← the one
// to the left; at the edge nothing happens; the new selection scrolls into
// view and the bubble (#0606) follows it. Run once in Light and once in
// Dark (a second launch in one session opens no window, so each appearance
// is its own class and VM run); Dark is the app's `-uiTestDarkAppearance`
// launch flag (SwitchyardApp.init, #0606).
//
// #0687 (from #0648): the bubble's whole frame stays inside the map's
// scroll view at main's tip and after the walk has scrolled the map. The
// per-lane clamp is `BranchMapBubbleLayout.placement`, unit-tested in
// `BranchMapBubbleTests` (every lane, both sides, narrow panes); these two
// checks are the wiring from that placement to the window.
//
// #0693 (from #0415): a sidebar click scrolls a far branch's tip into view,
// sideways (feature-deep) and downward (merged-old). Where the tips sit is
// `BranchMapLayout`, unit-tested in `BranchMapLayoutTests`; these clicks are
// the wiring from the sidebar to the map's scroll position.

import XCTest

class Spike0607MapArrowsSupport: XCTestCase {
    @MainActor
    func checkArrows(dark: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UITestMapFixture.repositoryPath, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitFast(timeout: 60), "the app opened no window")

        let subject = app.staticTexts["map-bubble-subject"]
        app.selectHistoryRow(subject: UITestMapFixture.mainTip)
        XCTAssertTrue(subject.waitFast(timeout: 10), "selecting main's tip showed no bubble")
        XCTAssertEqual(text(subject), UITestMapFixture.mainTip)
        let bubble = bubbleElement(in: app)
        let pane = app.scrollViews.containing(.staticText, identifier: "map-bubble-subject").firstMatch
        XCTAssertTrue(pane.exists, "no scroll view holds the bubble")
        checkInside(bubble, pane, at: UITestMapFixture.mainTip)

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
        XCTAssertTrue(mid.waitFast(timeout: 10), "no node for \(UITestMapFixture.midTip)")
        XCTAssertFalse(mid.isHittable, "\(UITestMapFixture.midTip) is already on screen -- the fixture is too narrow")
        for _ in 0..<26 { app.typeKey(.rightArrow, modifierFlags: []) }
        XCTAssertTrue(waitForSubject(subject, UITestMapFixture.midTip),
                      "26 × → from main's tip reads “\(text(subject))”, not \(UITestMapFixture.midTip)")
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline, !mid.isHittable { usleep(200_000) }
        XCTAssertTrue(mid.isHittable, "→ selected \(UITestMapFixture.midTip) but did not scroll it into view")
        XCTAssertTrue(subject.isHittable, "the bubble did not follow the selection into view")
        checkInside(bubble, pane, at: UITestMapFixture.midTip)
        app.keepScreenshot("0607-scrolled-\(dark ? "dark" : "light")", in: self)

        // Back to main's tip the way the walk came: centring lane 0's top
        // row clamps the map to its origin, #0415's launch state. 30, not
        // 26 -- extra ← at the left edge do nothing (checked above).
        for _ in 0..<30 { app.typeKey(.leftArrow, modifierFlags: []) }
        XCTAssertTrue(waitForSubject(subject, UITestMapFixture.mainTip),
                      "30 × ← from \(UITestMapFixture.midTip) reads “\(text(subject))”, not \(UITestMapFixture.mainTip)")
        checkSidebarScrolls(app)
    }

    /// #0415: clicking a far branch in the sidebar scrolls its tip into
    /// view. Runs after the walk has come back to main's tip, which left the
    /// map at its origin -- where #0415 started, feature-deep's tip off
    /// screen. No sidebar click on map-main: the walk back already puts main's
    /// tip in view. (#0693 round 1 tapped it via `sidebarRow(named:)`, which
    /// then matched the window subtitle -- fixed by #0695.)
    @MainActor
    func checkSidebarScrolls(_ app: XCUIApplication) {
        let main = app.historyRows(containing: UITestMapFixture.mainTip).firstMatch
        let deep = app.historyRows(containing: UITestMapFixture.deepTip).firstMatch
        XCTAssertTrue(pollUntil(timeout: 10) { main.isHittable }, "← back to main's tip did not scroll it into view")
        XCTAssertTrue(deep.waitFast(timeout: 10), "no node for the deep tip")
        XCTAssertTrue(pollUntil(timeout: 10) { !deep.isHittable },
                      "the deep tip is still on screen at main's tip -- the fixture is too narrow")
        app.keepScreenshot("branch-map", in: self)

        app.sidebarRow(named: UITestMapFixture.deepBranch).tap()
        XCTAssertTrue(pollUntil(timeout: 10) { deep.isHittable }, "clicking feature-deep did not scroll its tip into view")

        app.sidebarRow(named: UITestMapFixture.oldBranch).tap()
        let old = app.historyRows(containing: UITestMapFixture.oldTip).firstMatch
        XCTAssertTrue(old.waitFast(timeout: 10), "merged-old's tip never appeared")
        XCTAssertTrue(pollUntil(timeout: 10) { old.isHittable }, "clicking merged-old did not scroll its tip into view")
        app.keepScreenshot("branch-map-scrolled", in: self)
    }

    /// The bubble's container element (`BranchMapCommitBubble`, #0648).
    @MainActor
    func bubbleElement(in app: XCUIApplication) -> XCUIElement {
        let group = app.groups["map-bubble"]
        if group.waitFast(timeout: 5) { return group }
        return app.otherElements["map-bubble"]
    }

    /// #0648: waits for the scroll to settle (two equal reads), then asserts
    /// the bubble's frame lies inside the map pane's, never past it into
    /// the Detail pane.
    @MainActor
    func checkInside(_ bubble: XCUIElement, _ pane: XCUIElement, at subject: String) {
        XCTAssertTrue(bubble.exists, "the bubble has no “map-bubble” element")
        var last = CGRect.null
        for _ in 0..<40 {
            let now = bubble.frame
            if now == last { break }
            last = now
            usleep(300_000)
        }
        let frame = bubble.frame
        let bounds = pane.frame.insetBy(dx: -0.5, dy: -0.5)
        XCTAssertTrue(bounds.contains(frame),
                      "at “\(subject)”: the bubble \(frame) runs outside the map pane \(pane.frame)")
    }

    /// Waits until the bubble's subject reads `expected`.
    @MainActor
    func waitForSubject(_ subject: XCUIElement, _ expected: String) -> Bool {
        pollUntil(timeout: 10) { self.text(subject) == expected }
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
