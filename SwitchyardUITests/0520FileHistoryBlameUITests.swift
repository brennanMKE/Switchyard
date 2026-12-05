import XCTest

/// #0520: a file's history and blame (guide §11 decision 39). The Changes
/// view's Show History lists the commits that changed notes.txt, the one
/// before its rename included; Blame shows each line's commit and the
/// uncommitted line; clicking a line's commit returns to the map with it
/// selected (#0630: the inspector covers the map, so it closes), and the
/// Detail pane shows that commit. From the commit's changed files, Blame
/// reads the file at that commit.
///
/// #0689 (from #0630): the inspector opens full width over the map, both
/// from Show History and from a commit's Blame, and Esc returns to the map.
final class Spike0520FileHistoryBlameUITests: XCTestCase {
    @MainActor
    func testShowHistoryBlameAndSelectACommit() {
        let app = XCUIApplication()
        app.launchWithBlameFixture()
        let window = app.windows.firstMatch

        // #0630: the Uncommitted Changes row heads the map; its left edge is
        // the content area's.
        let mapRow = window.descendants(matching: .any)["working-changes-row"].firstMatch
        XCTAssertTrue(mapRow.waitFast(timeout: 30), "the map has no Uncommitted Changes row")
        let contentLeft = mapRow.frame.minX

        // Show History from the Changes view's row.
        let row = app.changesRow(UITestBlameFixture.file, staged: false)
        XCTAssertTrue(row.waitFast(timeout: 30), "no Changes row for notes.txt")
        row.rightClick()
        let showHistory = app.menuItems["Show History"]
        XCTAssertTrue(showHistory.waitFast(timeout: 10), "the row's menu has no Show History")
        showHistory.click()

        let path = app.fileInspectorPath()
        XCTAssertTrue(path.waitFast(timeout: 30), "Show History opened no inspector")
        XCTAssertTrue(app.text(containing: "Renamed from \(UITestBlameFixture.oldName)")
            .waitFast(timeout: 30), "the history did not follow the rename")
        assertFullWidth(path, mapRow: mapRow, contentLeft: contentLeft, window: window, "Show History")
        let history = XCTAttachment(screenshot: window.screenshot())
        history.name = "file-history"
        history.lifetime = .keepAlways
        add(history)

        // Blame: the uncommitted line, and a link per run of lines.
        let blameSegment = window.radioButtons["Blame"]
        XCTAssertTrue(blameSegment.waitFast(timeout: 10), "no Blame segment")
        // #0660 (#0432's trap): since #0630 the segment sits at the window's
        // top right, at {908, 102} -- inside the "App Background Activity"
        // banner macOS posts some seconds after launch. A click the banner
        // takes opens System Settings and selects nothing (the M10 run:
        // Blame still `value: 0`, Login Items in front). So a click that
        // shows no blame is retried once with the app brought back to the
        // front; the banner is gone once clicked. A blame with no
        // uncommitted line fails both attempts, so nothing is masked.
        let uncommitted = app.text(containing: "Not Committed Yet")
        var blameShown = false
        for attempt in 1...2 {
            app.activate()
            blameSegment.click()
            if uncommitted.waitFast(timeout: 30) {
                blameShown = true
                break
            }
            let missed = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            missed.name = "blame-missed-\(attempt)"
            missed.lifetime = .keepAlways
            add(missed)
        }
        XCTAssertTrue(blameShown, "the working-tree blame shows no uncommitted line")
        // A `.link`-style button is not always a `Button` to XCUI; match by
        // identifier across element types.
        let firstLink = window.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH 'blame-commit-'")).firstMatch
        XCTAssertTrue(firstLink.waitFast(timeout: 30), "the blame has no commit links")
        let blame = XCTAttachment(screenshot: window.screenshot())
        blame.name = "blame"
        blame.lifetime = .keepAlways
        add(blame)

        // Line 1 is the first commit's. Clicking it returns to the map
        // (#0630) with that commit selected, and the Detail pane shows it.
        firstLink.click()
        let node = app.historyRows(containing: UITestBlameFixture.firstSubject).firstMatch
        XCTAssertTrue(node.waitFast(timeout: 30), "no History row for the first commit")
        XCTAssertTrue(pollUntil(timeout: 30) { node.isSelected }, "the first commit's History row never selected")
        XCTAssertTrue(pollUntil(timeout: 30) { !path.exists }, "the inspector did not close")
        let headline = app.staticTexts.matching(NSPredicate(
            format: "value == %@ OR label == %@",
            UITestBlameFixture.firstSubject, UITestBlameFixture.firstSubject)).firstMatch
        XCTAssertTrue(headline.waitFast(timeout: 30),
                      "closing the inspector did not show the selected commit")

        // Blame from the commit's changed files: the file as it was then.
        let changedFile = app.staticTexts["commit-file-\(UITestBlameFixture.oldName)"]
        XCTAssertTrue(changedFile.waitFast(timeout: 30), "the commit lists no notes-old.txt")
        changedFile.rightClick()
        let blameItem = app.menuItems["Blame"]
        XCTAssertTrue(blameItem.waitFast(timeout: 10), "the file's menu has no Blame")
        blameItem.click()
        XCTAssertTrue(app.text(containing: "At ").waitFast(timeout: 30),
                      "the inspector does not say which commit it reads")
        XCTAssertTrue(app.text(containing: "bravo").waitFast(timeout: 30),
                      "the blame at the first commit does not show its own line")
        XCTAssertFalse(app.text(containing: "Not Committed Yet").exists,
                       "a blame at a commit shows an uncommitted line")
        assertFullWidth(path, mapRow: mapRow, contentLeft: contentLeft, window: window, "Blame")
        let atCommit = XCTAttachment(screenshot: window.screenshot())
        atCommit.name = "blame-at-commit"
        atCommit.lifetime = .keepAlways
        add(atCommit)

        // #0630: Esc returns to the map.
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(pollUntil(timeout: 10) { !path.exists }, "Esc did not leave the inspector")
        XCTAssertTrue(mapRow.waitFast(timeout: 10), "Esc did not show the map")
    }

    /// #0630: the inspector starts where the map did (in the Detail pane it
    /// started at least 360 pt further right), the map is hidden, and the
    /// Map button is there.
    @MainActor
    private func assertFullWidth(_ path: XCUIElement, mapRow: XCUIElement, contentLeft: CGFloat,
                                 window: XCUIElement, _ item: String,
                                 file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertLessThan(path.frame.minX, contentLeft + 60,
                          "\(item) is not full width: it starts at x \(path.frame.minX), the content area at \(contentLeft)",
                          file: file, line: line)
        XCTAssertTrue(pollUntil(timeout: 10) { !mapRow.exists }, "the map still shows beside \(item)",
                      file: file, line: line)
        XCTAssertTrue(window.buttons["file-inspector-close"].exists, "\(item) has no Map button",
                      file: file, line: line)
    }
}
