// 0631SearchResultsUITests.swift
//
// #0631 (umbrella #0629, guide §11 decision 50): while the History filter
// has text, its matches show as a column of rows -- subject, author, date --
// beside the map; clicking a row selects that commit (the bubble follows)
// and scrolls the map to it; clearing the filter removes the column. On
// #0410's map fixture "commit 1" matches exactly "near commit 1" (lane 1),
// "mid commit 1" (lane 26) and "deep commit 1" (lane 27). Light and Dark
// each get their own class and launch (a second launch in one session opens
// no window); Dark is the app's `-uiTestDarkAppearance` flag (#0606).

import XCTest

class Spike0631SearchResultsSupport: XCTestCase {
    static let query = "commit 1"
    static let matches = ["deep commit 1", "mid commit 1", "near commit 1"]

    @MainActor
    func checkResults(dark: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UITestMapFixture.repositoryPath, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 60), "the app opened no window")
        XCTAssertTrue(app.historyRows(containing: UITestMapFixture.mainTip).firstMatch.waitForExistence(timeout: 30),
                      "the map did not load")

        // No filter text, no results column: the map is the whole view.
        let results = app.buttons.matching(identifier: "history-search-result")
        XCTAssertEqual(results.count, 0, "result rows show before anything was searched")

        let filter = app.sidebarFilterField()
        XCTAssertTrue(filter.waitForExistence(timeout: 30), "no filter field")
        filter.click()
        filter.typeText(Self.query)
        XCTAssertTrue(app.matchCount("3 matches").waitForExistence(timeout: 10),
                      "the match bar does not say 3 matches for \"\(Self.query)\"")

        // One row per match, each labelled "subject, author, date".
        let rowsArrived = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "count == 3"), object: results)
        XCTAssertEqual(XCTWaiter().wait(for: [rowsArrived], timeout: 10), .completed,
                       "the results column shows \(results.count) rows, not 3")
        for subject in Self.matches {
            let row = resultRow(app, subject)
            XCTAssertTrue(row.exists, "no result row for \(subject)")
            XCTAssertTrue(row.label.contains(UITestFixture.author), "the \(subject) row has no author: \(row.label)")
        }
        // Beside the map, on its right: between the sidebar and the Detail
        // pane, with map lanes left of it. #0666: not "right of the
        // window's middle" -- the M10 run measured sidebar 0…384, lanes
        // 384…464, the column 464…744, Detail 744…1024, so the column's
        // minX (464) is left of the window's midX (512) by design. The
        // Detail-pane edge is checked below, once a row click has selected
        // a commit: typing only scrolls the map, it selects nothing (#0671).
        let row = resultRow(app, Self.matches[0])
        XCTAssertGreaterThan(row.frame.minX - filter.frame.maxX, 40,
                             "no room for map lanes between the sidebar and the results column")

        // Typing scrolled the map to the first match; pick a match whose
        // node is not on screen now, so the click has to scroll.
        usleep(1_000_000)
        guard let target = Self.matches.first(where: { subject in
            let node = app.historyRows(containing: subject).firstMatch
            return !node.exists || !node.isHittable
        }) else {
            XCTFail("every match is already on screen -- the fixture is too narrow to show a scroll")
            return
        }
        resultRow(app, target).click()

        let subject = app.staticTexts["map-bubble-subject"]
        XCTAssertTrue(subject.waitForExistence(timeout: 10), "clicking the \(target) row showed no bubble")
        let selected = NSPredicate { _, _ in self.text(subject) == target }
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: selected, object: nil)],
                                        timeout: 10), .completed,
                       "clicking the \(target) row selected “\(text(subject))”")
        // The click selected a commit, so the Detail pane shows its id; the
        // results column ends at the Detail pane's left edge.
        let detailOid = app.staticTexts["commit-detail-oid"]
        XCTAssertTrue(detailOid.waitForExistence(timeout: 10),
                      "clicking the \(target) row selected no commit: the Detail pane shows no id")
        XCTAssertLessThanOrEqual(resultRow(app, target).frame.maxX, detailOid.frame.minX,
                                 "the results column runs into the Detail pane")
        let node = app.historyRows(containing: target).firstMatch
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline, !(node.exists && node.isHittable) { usleep(200_000) }
        XCTAssertTrue(node.exists && node.isHittable, "clicking the \(target) row did not scroll the map to it")
        app.keepScreenshot("0631-search-results-\(dark ? "dark" : "light")", in: self)

        // Clearing the filter removes the column.
        filter.click()
        filter.typeKey("a", modifierFlags: .command)
        filter.typeKey(.delete, modifierFlags: [])
        XCTAssertTrue(app.waitUntilDisappears(resultRow(app, target), timeout: 10),
                      "the results column stayed after the filter was cleared")
    }

    /// The result row whose label starts with `subject`.
    @MainActor
    func resultRow(_ app: XCUIApplication, _ subject: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(
            format: "identifier == 'history-search-result' AND label BEGINSWITH %@", subject + ",")).firstMatch
    }

    /// A static text's string: macOS puts it in `value` or `label`.
    @MainActor
    func text(_ element: XCUIElement) -> String {
        guard element.exists else { return "" }
        if let value = element.value as? String, !value.isEmpty { return value }
        return element.label
    }
}

final class Spike0631SearchResultsLightUITests: Spike0631SearchResultsSupport {
    @MainActor
    func testSearchResultsBesideTheMapInLight() { checkResults(dark: false) }
}

final class Spike0631SearchResultsDarkUITests: Spike0631SearchResultsSupport {
    @MainActor
    func testSearchResultsBesideTheMapInDark() { checkResults(dark: true) }
}
