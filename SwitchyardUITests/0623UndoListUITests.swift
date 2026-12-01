// 0623UndoListUITests.swift
//
// #0623 (umbrella #0621, guide §11 decision 50): the list beside the
// toolbar's Undo button. Two Fixup with Parent steps on the fixture's
// "stack", then the list names both, newest first, and choosing the second
// row ("— Undo 2 steps") restores git's state from before the first fold in
// one walk once the #0624 preview's Undo 2 Steps is clicked; Redo then
// reads "Redo Fixup". Light and Dark are separate
// classes: a second launch in one session opens no window (#0606).

import XCTest

class Spike0623UndoListSupport: Spike0613ToolbarUndoSupport {
    @MainActor
    func checkUndoList(dark: Bool) {
        let repo = GitRepo(path: HistoryFixture.path("fixup"))
        let before = GitStateSnapshot(repo)
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", HistoryFixture.path("fixup"), "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 60), "the app opened no window")

        let list = app.descendants(matching: .any).matching(identifier: "toolbar-undo-list").firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 30), "the toolbar has no undo list beside Undo")

        // Two folds, each waited for in git before the next.
        app.selectHistoryRow(subject: HistoryFixture.stackTip)
        for survivor in [HistoryFixture.stackSplit, HistoryFixture.stackTwo] {
            let previous = repo.oid("stack")
            app.chooseCommitMenuItem("Fixup with Parent")
            XCTAssertTrue(
                repo.wait { repo.oid("stack") != previous && repo.subjects("stack").first == survivor },
                "the fold into “\(survivor)” never landed:\n\(repo.graph("stack"))")
        }
        let undo = app.buttons.matching(identifier: "toolbar-undo").firstMatch
        XCTAssertTrue(waitForLabel(undo, "Undo Fixup"), "the listing never reloaded after the folds")

        list.click()
        // #0645: each Fixup entry's label is the folded commit's subject —
        // the second fold folded "stack split", the first "stack tip".
        let newest = app.menuItems["Fixup “\(HistoryFixture.stackSplit)” · just now · you"]
        let older = app.menuItems["Fixup “\(HistoryFixture.stackTip)” · just now · you — Undo 2 steps"]
        XCTAssertTrue(newest.waitForExistence(timeout: 10),
                      "the list has no newest Fixup row; items: \(app.menuItems.allElementsBoundByIndex.map(\.title))")
        XCTAssertTrue(older.exists,
                      "the list has no “Undo 2 steps” row; items: \(app.menuItems.allElementsBoundByIndex.map(\.title))")
        XCTAssertTrue(older.isEnabled, "the “Undo 2 steps” row is disabled")
        app.keepScreenshot("0623-undo-list-\(dark ? "dark" : "light")", in: self)
        older.click()
        // #0624: a row opens "Undo 2 Steps will…"; its Undo button runs the walk.
        let confirm = app.buttons["undo-preview-confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 10), "choosing the row opened no preview")
        XCTAssertEqual(confirm.label, "Undo 2 Steps")
        XCTAssertTrue(XCTWaiter().wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "isEnabled == true"), object: confirm)], timeout: 30) == .completed,
                      "the preview's Undo 2 Steps never enabled")
        confirm.click()

        // One walk back past both folds: git is exactly as it started.
        repo.assertRestored(to: before, "Undo 2 steps from the list did not restore stack")
        let redo = app.buttons.matching(identifier: "toolbar-redo").firstMatch
        XCTAssertTrue(waitForLabel(redo, "Redo Fixup"), "the toolbar Redo reads “\(redo.label)” after Undo 2 steps")
        assertAppearance(app, of: undo, dark: dark)
    }
}

final class Spike0623UndoListLightUITests: Spike0623UndoListSupport {
    @MainActor
    func testUndoTwoStepsFromTheListInLight() { checkUndoList(dark: false) }
}

final class Spike0623UndoListDarkUITests: Spike0623UndoListSupport {
    @MainActor
    func testUndoTwoStepsFromTheListInDark() { checkUndoList(dark: true) }
}
