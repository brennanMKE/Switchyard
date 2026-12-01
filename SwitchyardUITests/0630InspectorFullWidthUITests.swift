// 0630InspectorFullWidthUITests.swift
//
// #0630 (umbrella #0629, guide §11 decision 50): File History and Blame open
// full width in the content area, over the map, like Quick View; Esc returns
// to the map. Light and Dark are separate classes (a second launch in one
// session opens no window); Dark is `-uiTestDarkAppearance` (#0606).

import XCTest

class Spike0630InspectorFullWidthSupport: XCTestCase {
    @MainActor
    func checkInspectorFullWidth(dark: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UITestBlameFixture.repositoryPath, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 60), "the app opened no window")
        let appearance = dark ? "dark" : "light"
        let window = app.windows.firstMatch

        // The Uncommitted Changes row heads the map: its left edge is the
        // content area's.
        let mapRow = window.descendants(matching: .any)["working-changes-row"].firstMatch
        XCTAssertTrue(mapRow.waitForExistence(timeout: 30), "the map has no Uncommitted Changes row")
        let contentLeft = mapRow.frame.minX
        let path = app.fileInspectorPath()

        for (item, marker, shot) in [
            ("Show History", "Renamed from \(UITestBlameFixture.oldName)", "file-history"),
            ("Blame", "Not Committed Yet", "blame"),
        ] {
            let row = app.changesRow(UITestBlameFixture.file, staged: false)
            XCTAssertTrue(row.waitForExistence(timeout: 30), "no Changes row for notes.txt")
            row.rightClick()
            let menuItem = app.menuItems[item]
            XCTAssertTrue(menuItem.waitForExistence(timeout: 10), "the row's menu has no \(item)")
            menuItem.click()

            XCTAssertTrue(path.waitForExistence(timeout: 30), "\(item) opened no inspector")
            XCTAssertTrue(app.text(containing: marker).waitForExistence(timeout: 30),
                          "\(item) does not show “\(marker)”")
            // Full width: it starts where the map did. In the Detail pane
            // it started at least 360 pt (the map's minimum) further right.
            XCTAssertLessThan(path.frame.minX, contentLeft + 60,
                              "\(item) is not full width: it starts at x \(path.frame.minX), the content area at \(contentLeft)")
            XCTAssertTrue(waitForGone(mapRow), "the map still shows beside \(item)")
            XCTAssertTrue(window.buttons["file-inspector-close"].exists, "\(item) has no Map button")
            app.keepScreenshot("0630-\(shot)-\(appearance)", in: self)

            // Esc returns to the map.
            app.typeKey(.escape, modifierFlags: [])
            XCTAssertTrue(waitForGone(path), "Esc did not leave \(item)")
            XCTAssertTrue(mapRow.waitForExistence(timeout: 10), "Esc did not show the map")
        }
        app.keepScreenshot("0630-map-again-\(appearance)", in: self)
    }

    @MainActor
    func waitForGone(_ element: XCUIElement) -> Bool {
        let gone = NSPredicate { _, _ in !element.exists }
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: gone, object: nil)],
                                timeout: 10) == .completed
    }
}

final class Spike0630InspectorFullWidthLightUITests: Spike0630InspectorFullWidthSupport {
    @MainActor
    func testHistoryAndBlameOpenFullWidthInLight() { checkInspectorFullWidth(dark: false) }
}

final class Spike0630InspectorFullWidthDarkUITests: Spike0630InspectorFullWidthSupport {
    @MainActor
    func testHistoryAndBlameOpenFullWidthInDark() { checkInspectorFullWidth(dark: true) }
}
