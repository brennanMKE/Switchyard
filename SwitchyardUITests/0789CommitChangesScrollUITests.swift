// 0789CommitChangesScrollUITests.swift
//
// #0789: the commit changes window's file list and diff both scroll to the
// end -- the last file row and the last diff line come entirely into view,
// inside the window, not under a band at its bottom. The fixture
// (scripts/uitest-fixtures/make-scroll-fixture.sh) commits forty-one files,
// the last of them zz-long.txt with 300 lines.

import XCTest

enum UITestScrollFixture {
    static let repositoryPath = "/Users/admin/uitest-scroll-repo"
    static let subject = "0789 many files"
    static let lastFile = "zz-long.txt"
    static let lastLine = "0789 last diff line"
}

final class Spike0789CommitChangesScrollUITests: XCTestCase {
    @MainActor
    func testFileListAndDiffScrollToTheirLastRows() {
        let app = XCUIApplication()
        app.launchWithRemoteFixture(UITestScrollFixture.repositoryPath)

        let row = app.historyRows(containing: UITestScrollFixture.subject).firstMatch
        XCTAssertTrue(row.waitFast(timeout: 30), "no History row for the many-files commit")
        row.doubleClick()
        let window = app.windows.matching(NSPredicate(
            format: "title CONTAINS %@", UITestScrollFixture.subject)).firstMatch
        XCTAssertTrue(window.waitFast(timeout: 30), "double-clicking the row opened no changes window")

        // The file list: an outline or a table, whichever SwiftUI's List is.
        let list = window.outlines.firstMatch.exists ? window.outlines.firstMatch : window.tables.firstMatch
        XCTAssertTrue(list.waitFast(timeout: 30), "the changes window shows no file list")
        XCTAssertTrue(list.staticTexts["file01.txt"].waitFast(timeout: 30), "the file list is not loaded")
        for _ in 0..<6 { list.scroll(byDeltaX: 0, deltaY: -2000) }
        let lastRow = list.staticTexts[UITestScrollFixture.lastFile]
        XCTAssertTrue(lastRow.waitFast(timeout: 10), "the file list has no \(UITestScrollFixture.lastFile) row")

        // The diff: selecting the last file scrolls its diff to the top;
        // then scroll the diff (the window's right side) to its end.
        lastRow.click()
        let diffPoint = window.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.6))
        for _ in 0..<12 { diffPoint.scroll(byDeltaX: 0, deltaY: -3000) }
        let lastLine = window.staticTexts.matching(NSPredicate(
            format: "label CONTAINS %@ OR value CONTAINS %@",
            UITestScrollFixture.lastLine, UITestScrollFixture.lastLine)).firstMatch
        XCTAssertTrue(lastLine.waitFast(timeout: 10), "the diff has no last line")

        let frames = [
            "window \(window.frame)",
            "list \(list.frame)",
            "lastRow \(lastRow.frame)",
            "lastLine \(lastLine.frame)",
        ] + window.scrollViews.allElementsBoundByIndex.map { "scrollView \($0.frame)" }
        let note = XCTAttachment(string: frames.joined(separator: "\n"))
        note.name = "0789-frames"
        note.lifetime = .keepAlways
        add(note)
        shot(window, "0789-scrolled-to-end")
        let screen = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screen.name = "0789-screen"
        screen.lifetime = .keepAlways
        add(screen)

        // Both lie fully inside the window's visible content area. The
        // window frame includes no bottom bar of its own (the window has
        // none), so its bottom edge is the bound.
        let bounds = window.frame
        for (what, element) in [("the last file row", lastRow), ("the last diff line", lastLine)] {
            let f = element.frame
            XCTAssertGreaterThanOrEqual(f.minY, bounds.minY, "\(what) starts above the window: \(f) in \(bounds)")
            XCTAssertLessThanOrEqual(f.maxY, bounds.maxY - 1, "\(what) ends below the window: \(f) in \(bounds)")
        }
        // The scroll views end inside the window too -- they are what clip.
        for scroll in window.scrollViews.allElementsBoundByIndex {
            XCTAssertLessThanOrEqual(scroll.frame.maxY, bounds.maxY + 0.5,
                                     "a scroll view runs past the window's bottom: \(scroll.frame) in \(bounds)")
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
