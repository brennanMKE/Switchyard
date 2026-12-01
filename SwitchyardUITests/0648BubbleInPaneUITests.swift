// 0648BubbleInPaneUITests.swift
//
// #0648 (umbrella #0605, guide §11 decision 50): the commit bubble stays
// inside the map pane. Walks → from main's tip across every lane to
// feature-mid's tip -- first unscrolled toward the pane's right edge, then
// with the map scrolled horizontally (#0607 centres each selection) -- and
// after each step checks the bubble's whole frame lies inside the map's
// scroll view, never past it into the Detail pane. Run once in Light and
// once in Dark (a second launch in one session opens no window, so each
// appearance is its own class and VM run).

import XCTest

class Spike0648BubbleInPaneSupport: XCTestCase {
    @MainActor
    func checkBubbleStaysInPane(dark: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UITestMapFixture.repositoryPath, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 60), "the app opened no window")

        let subject = app.staticTexts["map-bubble-subject"]
        app.selectHistoryRow(subject: UITestMapFixture.mainTip)
        XCTAssertTrue(subject.waitForExistence(timeout: 10), "selecting main's tip showed no bubble")
        let bubble = bubbleElement(in: app)
        XCTAssertTrue(bubble.exists, "the bubble has no “map-bubble” element")
        let pane = app.scrollViews.containing(.staticText, identifier: "map-bubble-subject").firstMatch
        XCTAssertTrue(pane.exists, "no scroll view holds the bubble")
        checkInside(bubble, pane, step: 0, subject: text(subject))

        // 26 × → reaches feature-mid's tip (#0607's fixture walk).
        for step in 1...26 {
            let before = text(subject)
            app.typeKey(.rightArrow, modifierFlags: [])
            XCTAssertTrue(waitUntilChanged(subject, from: before), "→ #\(step) did not move the selection off “\(before)”")
            checkInside(bubble, pane, step: step, subject: text(subject))
        }
        XCTAssertEqual(text(subject), UITestMapFixture.midTip, "26 × → did not reach \(UITestMapFixture.midTip)")
        app.keepScreenshot("0648-scrolled-\(dark ? "dark" : "light")", in: self)
    }

    /// The bubble's container element (`BranchMapCommitBubble`, #0648).
    @MainActor
    func bubbleElement(in app: XCUIApplication) -> XCUIElement {
        let group = app.groups["map-bubble"]
        if group.waitForExistence(timeout: 5) { return group }
        return app.otherElements["map-bubble"]
    }

    /// Waits for the scroll animation to settle (two equal reads), then
    /// asserts the bubble's frame lies inside the pane's.
    @MainActor
    func checkInside(_ bubble: XCUIElement, _ pane: XCUIElement, step: Int, subject: String) {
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
                      "step \(step) (“\(subject)”): the bubble \(frame) runs outside the map pane \(pane.frame)")
    }

    @MainActor
    func waitUntilChanged(_ subject: XCUIElement, from old: String) -> Bool {
        let changed = NSPredicate { _, _ in self.text(subject) != old }
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: changed, object: nil)],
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

final class Spike0648BubbleInPaneLightUITests: Spike0648BubbleInPaneSupport {
    @MainActor
    func testBubbleStaysInThePaneInLight() { checkBubbleStaysInPane(dark: false) }
}

final class Spike0648BubbleInPaneDarkUITests: Spike0648BubbleInPaneSupport {
    @MainActor
    func testBubbleStaysInThePaneInDark() { checkBubbleStaysInPane(dark: true) }
}
