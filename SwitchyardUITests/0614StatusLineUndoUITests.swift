// 0614StatusLineUndoUITests.swift
//
// #0614 (umbrella #0612, guide §11 decision 50): after Fixup with Parent the
// status line says what happened — "Fixed up “stack tip” into “stack
// split”" — with an Undo link; the link undoes it (git state back to the
// pre-fixup snapshot) and the line reads "Undid Fixup" with "Redo ⇧⌘Z";
// that link redoes it (git state back to the post-fixup snapshot) and the
// line reads "Redid Fixup". Run once in Light and once in Dark (each its
// own class and VM run; Dark is `-uiTestDarkAppearance`, #0606).

import XCTest

class Spike0614StatusLineUndoSupport: XCTestCase {
    @MainActor
    func checkUndoLink(dark: Bool) {
        let repo = GitRepo(path: HistoryFixture.path("fixup"))
        let before = GitStateSnapshot(repo)
        let tip = repo.oid("stack")
        let grandparent = repo.oid("stack~2")
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", HistoryFixture.path("fixup"), "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 60), "the app opened no window")
        let appearance = dark ? "dark" : "light"
        let message = app.staticTexts.matching(identifier: "status-line-message").firstMatch
        let link = app.descendants(matching: .any).matching(identifier: "status-line-link").firstMatch

        app.selectHistoryRow(subject: HistoryFixture.stackTip)
        app.chooseCommitMenuItem("Fixup with Parent")
        XCTAssertTrue(
            repo.wait { repo.oid("stack") != tip && repo.headBranch() == "stack"
                && repo.parents(of: "stack") == [grandparent] },
            "the fold never landed:\n\(repo.graph("stack"))")
        let after = GitStateSnapshot(repo)

        let fixedUp = "Fixed up “\(HistoryFixture.stackTip)” into “\(HistoryFixture.stackSplit)”"
        XCTAssertTrue(waitForText(message, fixedUp),
                      "the status line reads “\(message.label)” / “\(String(describing: message.value))”, not “\(fixedUp)”")
        XCTAssertTrue(waitForText(link, "Undo"), "the status line has no Undo link (“\(link.label)”)")
        app.keepScreenshot("0614-fixed-up-\(appearance)", in: self)

        link.click()
        repo.assertRestored(to: before, "the status line's Undo did not restore stack")
        XCTAssertTrue(waitForText(message, "Undid Fixup"),
                      "after Undo the status line reads “\(message.label)”, not “Undid Fixup”")
        XCTAssertTrue(waitForText(link, "Redo ⇧⌘Z"), "after Undo the link reads “\(link.label)”, not “Redo ⇧⌘Z”")
        app.keepScreenshot("0614-undid-\(appearance)", in: self)

        link.click()
        repo.assertRestored(to: after, "the status line's Redo did not put the fixup back")
        XCTAssertTrue(waitForText(message, "Redid Fixup"),
                      "after Redo the status line reads “\(message.label)”, not “Redid Fixup”")
        XCTAssertTrue(waitForText(link, "Undo"), "after Redo the link reads “\(link.label)”, not “Undo”")
    }

    /// Waits until `element`'s label, title or value is `text` — the line
    /// follows the journal listing, which reloads after each step.
    @MainActor
    func waitForText(_ element: XCUIElement, _ text: String) -> Bool {
        let matches = NSPredicate(format: "label == %@ OR title == %@ OR value == %@", text, text, text)
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: matches, object: element)],
                                timeout: 30) == .completed
    }
}

final class Spike0614StatusLineUndoLightUITests: Spike0614StatusLineUndoSupport {
    @MainActor
    func testStatusLineUndoAndRedoLinksInLight() { checkUndoLink(dark: false) }
}

final class Spike0614StatusLineUndoDarkUITests: Spike0614StatusLineUndoSupport {
    @MainActor
    func testStatusLineUndoAndRedoLinksInDark() { checkUndoLink(dark: true) }
}
