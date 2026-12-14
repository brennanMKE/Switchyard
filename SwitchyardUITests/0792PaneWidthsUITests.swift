// 0792PaneWidthsUITests.swift
//
// #0792: the sidebar (at most 360 pt) and detail pane (at most 520 pt) are
// capped, so a wide window gives its width to the map.

import XCTest

final class Spike0792PaneWidthsUITests: XCTestCase {
    @MainActor
    private func pane(_ window: XCUIElement, _ id: String) -> XCUIElement {
        let group = window.groups[id]
        if group.waitFast(timeout: 10) { return group }
        return window.descendants(matching: .any)[id].firstMatch
    }

    @MainActor
    func testTheMapGetsTheWidth() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UITestMapFixture.repositoryPath, "-uiTestRealSurfaces"]
        app.launch()
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitFast(timeout: 60), "no window")
        // The VM window opens at about 1024 pt; measured in-process the
        // expected widths there are 260 / 482 / 280.

        let sidebar = pane(window, "pane-sidebar")
        let history = pane(window, "pane-history")
        let detail = pane(window, "pane-detail")
        XCTAssertTrue(sidebar.exists, "no pane-sidebar")
        XCTAssertTrue(history.exists, "no pane-history")
        XCTAssertTrue(detail.exists, "no pane-detail")

        let s = sidebar.frame.width, h = history.frame.width, d = detail.frame.width
        print("#0792 widths: window \(window.frame.width) sidebar \(s) history \(h) detail \(d)")

        let shot = XCTAttachment(screenshot: window.screenshot())
        shot.name = "0792-pane-widths"
        shot.lifetime = .keepAlways
        add(shot)

        XCTAssertLessThanOrEqual(s, 361, "sidebar wider than 360 pt")
        XCTAssertLessThanOrEqual(d, 521, "detail wider than 520 pt")
        XCTAssertGreaterThan(h, s, "map not wider than sidebar")
        XCTAssertGreaterThan(h, d, "map not wider than detail")
        XCTAssertGreaterThan(h, window.frame.width * 0.4, "map not over 40% of the window")
    }
}
