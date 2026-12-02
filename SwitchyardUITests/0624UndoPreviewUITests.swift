// 0624UndoPreviewUITests.swift
//
// #0624 (umbrella #0621, guide §11 decision 50): "Undo X will…". Fixup with
// Parent on the fixture's "stack", then choosing the list's row opens a
// popover that says what the undo will do — stack moves from the fold back
// to the old tip, two commits return, one leaves, the files are unchanged,
// no remote — and does nothing until its Undo button is clicked. Cancel
// leaves git alone; an edit made after the fold turns the preview into a
// refusal (#0622) with Undo disabled; with the edit put back, Undo restores
// git's state exactly and Redo reads "Redo Fixup". Light and Dark are
// separate classes: a second launch in one session opens no window (#0606).

import AppKit
import XCTest

class Spike0624UndoPreviewSupport: Spike0613ToolbarUndoSupport {
    @MainActor
    func checkUndoPreview(dark: Bool) {
        let path = HistoryFixture.path("fixup")
        let repo = GitRepo(path: path)
        let before = GitStateSnapshot(repo)
        let oldTip = repo.oid("stack")
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", path, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 60), "the app opened no window")
        let list = app.descendants(matching: .any).matching(identifier: "toolbar-undo-list").firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 30), "the toolbar has no undo list beside Undo")

        // One fold: "stack tip" into "stack split".
        app.selectHistoryRow(subject: HistoryFixture.stackTip)
        app.chooseCommitMenuItem("Fixup with Parent")
        XCTAssertTrue(
            repo.wait { repo.oid("stack") != oldTip && repo.subjects("stack").first == HistoryFixture.stackSplit },
            "the fold never landed:\n\(repo.graph("stack"))")
        let folded = repo.oid("stack")
        let undo = app.buttons.matching(identifier: "toolbar-undo").firstMatch
        XCTAssertTrue(waitForLabel(undo, "Undo Fixup"), "the listing never reloaded after the fold")
        let rowTitle = "Fixup “\(HistoryFixture.stackTip)” · just now · you"

        // 1. The preview says what will happen, and Cancel does nothing.
        let popover = openPreview(app, list: list, row: rowTitle)
        let lines = app.staticTexts.matching(identifier: "undo-preview-line").allElementsBoundByIndex.map { text($0) }
        for expected in [
            "Move stack \(folded.prefix(7)) → \(oldTip.prefix(7))",
            "Commits that return: 2",
            "Commits that leave the branches (Redo brings them back): 1",
            "Staged: unchanged",
            "Unstaged: unchanged",
            "No remotes",
        ] {
            XCTAssertTrue(lines.contains(expected), "the preview has no “\(expected)”; lines: \(lines)")
        }
        XCTAssertTrue(lines.contains("\(oldTip.prefix(7)) \(HistoryFixture.stackTip)"),
                      "the returning “stack tip” commit is not listed; lines: \(lines)")
        XCTAssertTrue(app.buttons["undo-preview-confirm"].isEnabled, "Undo Fixup is disabled with nothing refused")
        keepScreen("0624-undo-preview-\(dark ? "dark" : "light")")
        assertPopoverAppearance(popover, dark: dark)
        app.buttons["undo-preview-cancel"].click()
        XCTAssertTrue(popover.waitForNonExistence(timeout: 10), "Cancel did not close the preview")
        XCTAssertEqual(repo.oid("stack"), folded, "Cancel changed stack")

        // 2. An edit made after the fold: the preview names it and Undo is disabled.
        let edited = path + "/s4.txt"
        XCTAssertNoThrow(try "edited after the fold\n".write(toFile: edited, atomically: true, encoding: .utf8))
        _ = openPreview(app, list: list, row: rowTitle)
        let warning = app.staticTexts.matching(identifier: "undo-preview-warning").firstMatch
        XCTAssertTrue(warning.waitForExistence(timeout: 30), "the preview does not warn about s4.txt")
        XCTAssertTrue(text(warning).contains("s4.txt"), "the warning reads “\(text(warning))”")
        // #0650: Stash & Undo takes Undo's place over a later edit.
        XCTAssertTrue(app.buttons["undo-preview-stash-and-undo"].waitForExistence(timeout: 10),
                      "the preview offers no Stash & Undo over a later edit")
        XCTAssertFalse(app.buttons["undo-preview-confirm"].exists, "Undo is offered over a later edit")
        keepScreen("0624-undo-preview-refused-\(dark ? "dark" : "light")")
        app.buttons["undo-preview-cancel"].click()
        XCTAssertNoThrow(try "tip\n".write(toFile: edited, atomically: true, encoding: .utf8))
        XCTAssertTrue(repo.isClean(), "putting s4.txt back left changes: \(repo.porcelain())")

        // 3. Undo from the preview: git is exactly as it started.
        _ = openPreview(app, list: list, row: rowTitle)
        let confirm = app.buttons["undo-preview-confirm"]
        XCTAssertTrue(waitForEnabled(confirm), "Undo Fixup never enabled once s4.txt was put back")
        confirm.click()
        repo.assertRestored(to: before, "Undo Fixup from the preview did not restore stack")
        let redo = app.buttons.matching(identifier: "toolbar-redo").firstMatch
        XCTAssertTrue(waitForLabel(redo, "Redo Fixup"), "the toolbar Redo reads “\(redo.label)” after the undo")
        assertAppearance(app, of: undo, dark: dark)
    }

    /// Opens the list, chooses `row`, and waits for the loaded preview.
    @MainActor
    func openPreview(_ app: XCUIApplication, list: XCUIElement, row: String,
                     file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        list.click()
        let item = app.menuItems[row]
        XCTAssertTrue(item.waitForExistence(timeout: 10),
                      "the list has no “\(row)”; items: \(app.menuItems.allElementsBoundByIndex.map(\.title))",
                      file: file, line: line)
        item.click()
        let heading = app.staticTexts.matching(identifier: "undo-preview-heading").firstMatch
        XCTAssertTrue(heading.waitForExistence(timeout: 10), "choosing the row opened no preview",
                      file: file, line: line)
        XCTAssertEqual(text(heading), "Undo Fixup will…", file: file, line: line)
        let loaded = NSPredicate(format: "count > 0")
        let lines = app.staticTexts.matching(identifier: "undo-preview-line")
        _ = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: loaded, object: lines)], timeout: 30)
        return app.popovers.firstMatch
    }

    /// A static text's string. SwiftUI `Text` on macOS carries it in
    /// `value` and leaves `label` empty (#0658: the VM read every preview
    /// line as ""), so read `value` first and fall back to `label`.
    @MainActor
    func text(_ element: XCUIElement) -> String {
        guard element.exists else { return "" }
        if let value = element.value as? String, !value.isEmpty { return value }
        return element.label
    }

    @MainActor
    func waitForEnabled(_ element: XCUIElement) -> Bool {
        XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"),
                                                          object: element)], timeout: 30) == .completed
    }

    /// The whole screen — a popover is its own window, outside the
    /// repository window's screenshot.
    @MainActor
    func keepScreen(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// The popover's own background below its buttons follows the appearance.
    @MainActor
    func assertPopoverAppearance(_ popover: XCUIElement, dark: Bool) {
        XCTAssertTrue(popover.exists, "no popover element to sample")
        let frame = popover.frame
        let strip = CGRect(x: frame.minX + 8, y: frame.maxY - 7, width: 40, height: 3)
        let luminance = meanLuminance(of: popover.screenshot(), window: frame, rect: strip)
        if dark {
            XCTAssertLessThan(luminance, 0.45, "the preview is light in Dark mode (luminance \(luminance))")
        } else {
            XCTAssertGreaterThan(luminance, 0.55, "the preview is dark in Light mode (luminance \(luminance))")
        }
    }
}

final class Spike0624UndoPreviewLightUITests: Spike0624UndoPreviewSupport {
    @MainActor
    func testUndoPreviewInLight() { checkUndoPreview(dark: false) }
}

final class Spike0624UndoPreviewDarkUITests: Spike0624UndoPreviewSupport {
    @MainActor
    func testUndoPreviewInDark() { checkUndoPreview(dark: true) }
}
