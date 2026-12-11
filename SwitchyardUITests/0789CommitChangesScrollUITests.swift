// 0789CommitChangesScrollUITests.swift
//
// #0789: the commit changes window's file list and diff both scroll to the
// end -- the last file row and the last diff line come entirely into view,
// inside the window, not under a band at its bottom. The fixture
// (scripts/uitest-fixtures/make-scroll-fixture.sh) commits forty-one files,
// the last of them zz-long.txt with 300 lines.
//
// Two places show those changes: Quick View in the main window, over whose
// bottom edge the Transport bar sits (the band in the issue's screenshot;
// `-uiTestTransportBar` draws it in a UI-test launch), and the separate
// Show Changes window.

import XCTest

enum UITestScrollFixture {
    static let repositoryPath = "/Users/admin/uitest-scroll-repo"
    static let subject = "0789 many files"
    static let lastFile = "zz-long.txt"
    static let lastLine = "0789 last diff line"
}

final class Spike0789CommitChangesScrollUITests: XCTestCase {
    /// Quick View in the main window: the last row and the last line end
    /// above the Transport bar, not under it.
    @MainActor
    func testQuickViewScrollsAboveTheTransportBar() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-uiTestRepository", UITestScrollFixture.repositoryPath, "-uiTestRealSurfaces", "-uiTestTransportBar",
        ]
        app.launch()
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitFast(timeout: 60), "the app opened no window")
        let bar = window.disclosureTriangles["Transport"].exists
            ? window.disclosureTriangles["Transport"]
            : window.descendants(matching: .any).matching(NSPredicate(format: "label == 'Transport'")).firstMatch
        XCTAssertTrue(bar.waitFast(timeout: 30), "the main window shows no Transport bar")

        app.selectHistoryRow(subject: UITestScrollFixture.subject)
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(app.staticTexts["quick-view-subject"].waitFast(timeout: 10), "Space showed no Quick View")

        // The bar's top edge: the Transport row's frame, padded 6 pt above.
        let barTop = bar.frame.minY - 6
        checkScrollsToEnd(in: window, above: barTop, name: "0789-quick-view")
    }

    /// The separate Show Changes window, which has no bar: the window's
    /// bottom edge is the bound.
    @MainActor
    func testChangesWindowScrollsToItsEnd() {
        let app = XCUIApplication()
        app.launchWithRemoteFixture(UITestScrollFixture.repositoryPath)
        let row = app.historyRows(containing: UITestScrollFixture.subject).firstMatch
        XCTAssertTrue(row.waitFast(timeout: 30), "no History row for the many-files commit")
        row.doubleClick()
        let window = app.windows.matching(NSPredicate(
            format: "title CONTAINS %@", UITestScrollFixture.subject)).firstMatch
        XCTAssertTrue(window.waitFast(timeout: 30), "double-clicking the row opened no changes window")
        checkScrollsToEnd(in: window, above: window.frame.maxY, name: "0789-changes-window")
    }

    /// Scrolls the commit's file list and its diff to their ends and checks
    /// the last file row and the last diff line lie wholly inside `window`
    /// and above `bottom` (screen points, y down).
    @MainActor
    private func checkScrollsToEnd(in window: XCUIElement, above bottom: CGFloat, name: String,
                                   file: StaticString = #filePath, line: UInt = #line) {
        let holdsFirst = NSPredicate(format: "label == 'file01.txt' OR value == 'file01.txt'")
        let outline = window.outlines.containing(holdsFirst).firstMatch
        _ = outline.waitFast(timeout: 30)
        let list = outline.exists ? outline : window.tables.containing(holdsFirst).firstMatch
        XCTAssertTrue(list.waitFast(timeout: 30), "no file list holds file01.txt", file: file, line: line)
        for _ in 0..<6 { list.scroll(byDeltaX: 0, deltaY: -2000) }
        let lastRow = list.staticTexts[UITestScrollFixture.lastFile]
        XCTAssertTrue(lastRow.waitFast(timeout: 10), "the file list has no \(UITestScrollFixture.lastFile) row",
                      file: file, line: line)

        // Selecting the last file scrolls its diff to the top; then scroll
        // the diff (right of the file list) to its end.
        lastRow.click()
        let diffPoint = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: list.frame.maxX + 200 - window.frame.minX, dy: (bottom - window.frame.minY) - 120))
        for _ in 0..<12 { diffPoint.scroll(byDeltaX: 0, deltaY: -3000) }
        let lastLine = window.staticTexts.matching(NSPredicate(
            format: "label CONTAINS %@ OR value CONTAINS %@",
            UITestScrollFixture.lastLine, UITestScrollFixture.lastLine)).firstMatch
        XCTAssertTrue(lastLine.waitFast(timeout: 10), "the diff has no last line", file: file, line: line)

        let frames = [
            "window \(window.frame)", "bottom \(bottom)", "list \(list.frame)",
            "lastRow \(lastRow.frame)", "lastLine \(lastLine.frame)",
        ] + window.scrollViews.allElementsBoundByIndex.map { "scrollView \($0.frame)" }
        let note = XCTAttachment(string: frames.joined(separator: "\n"))
        note.name = "\(name)-frames"
        note.lifetime = .keepAlways
        add(note)
        shot(window, name)

        let bounds = window.frame
        for (what, element) in [("the last file row", lastRow), ("the last diff line", lastLine)] {
            let f = element.frame
            XCTAssertGreaterThanOrEqual(f.minY, bounds.minY, "\(what) starts above the window: \(f) in \(bounds)",
                                        file: file, line: line)
            XCTAssertLessThanOrEqual(f.maxY, min(bottom, bounds.maxY) + 0.5,
                                     "\(what) ends under the bottom bar or edge (\(bottom)): \(f) in \(bounds)",
                                     file: file, line: line)
        }
    }

    @MainActor
    private func shot(_ element: XCUIElement, _ name: String) {
        let attachment = XCTAttachment(screenshot: element.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
