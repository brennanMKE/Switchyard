// 0597SheetRewriteUITests.swift
//
// #0597: Edit Message… and Split… — the two rewrites composed in a sheet —
// from the Commit menu, checked against git, then taken back with Undo.
// #0684: steps of Spike0684StackOpsUITests' chain.

import XCTest

extension HistoryOpChainSpike {
    @MainActor
    func editMessageThenUndo(_ app: XCUIApplication, _ repo: GitRepo) {
        let before = GitStateSnapshot(repo)
        let tip = repo.oid("stack")
        app.selectHistoryRow(subject: HistoryFixture.stackTwo)
        app.chooseCommitMenuItem("Edit Message…")
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitFast(timeout: 30), "no Edit Commit Message sheet")
        let editor = sheet.textViews.firstMatch
        editor.click()
        editor.typeKey("a", modifierFlags: .command)
        editor.typeText("stack two reworded")
        app.keepScreenshot("0597-edit-sheet", in: self)
        sheet.buttons["Save"].click()

        XCTAssertTrue(repo.wait { repo.oid("stack") != tip && repo.headBranch() == "stack" }, "stack never moved")
        XCTAssertEqual(Array(repo.subjects("stack").prefix(4)),
                       ["stack tip", "stack split", "stack two reworded", "stack one"])
        XCTAssertEqual(repo.porcelain(), "")
        app.keepScreenshot("0597-reworded", in: self)

        app.chooseEditMenuItem("Undo Edit Message")
        repo.assertRestored(to: before, "Undo Edit Message did not restore stack")
    }

    @MainActor
    func splitThenUndo(_ app: XCUIApplication, _ repo: GitRepo) {
        let before = GitStateSnapshot(repo)
        let tip = repo.oid("stack")
        let two = repo.oid("stack~2")
        app.selectHistoryRow(subject: HistoryFixture.stackSplit)
        app.chooseCommitMenuItem("Split…")
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitFast(timeout: 30), "no Split sheet")
        let hunk = sheet.staticTexts["+split a"].firstMatch
        XCTAssertTrue(hunk.waitFast(timeout: 30), "the Split sheet lists no split-a.txt hunk")
        hunk.click()
        app.keepScreenshot("0597-split-sheet", in: self)
        sheet.buttons["Split"].click()

        XCTAssertTrue(repo.wait { repo.oid("stack") != tip && repo.headBranch() == "stack" }, "stack never moved")
        XCTAssertEqual(repo.oid("stack~3"), two, "the split is not on “stack two”:\n\(repo.graph("stack"))")
        // The hunk clicked in the sheet is the first half (SplitTests owns
        // the second half and the unchanged tip tree).
        XCTAssertEqual(repo.lsTree("stack~2").filter { $0.hasPrefix("split-") }, ["split-a.txt"],
                       "the first half does not hold exactly the selected hunk")
        XCTAssertEqual(repo.porcelain(), "")
        app.keepScreenshot("0597-split", in: self)

        app.chooseEditMenuItem("Undo Split")
        repo.assertRestored(to: before, "Undo Split did not restore stack")
    }
}
