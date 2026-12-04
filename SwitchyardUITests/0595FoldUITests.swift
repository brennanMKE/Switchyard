// 0595FoldUITests.swift
//
// #0595: Squash with Parent… (sheet, combined message) and Fixup with Parent
// on the tip, from the Commit menu, checked against git, then taken back
// with Edit ▸ Undo. #0684: steps of Spike0684StackOpsUITests' chain.

import XCTest

extension HistoryOpChainSpike {
    @MainActor
    func squashThenUndo(_ app: XCUIApplication, _ repo: GitRepo) {
        let before = GitStateSnapshot(repo)
        let tip = repo.oid("stack")
        let grandparent = repo.oid("stack~2")
        app.selectHistoryRow(subject: HistoryFixture.stackTip)
        app.chooseCommitMenuItem("Squash with Parent…")
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitFast(timeout: 30), "no Squash sheet")
        app.keepScreenshot("0595-squash-sheet", in: self)
        sheet.buttons["Squash"].click()

        XCTAssertTrue(repo.wait { repo.oid("stack") != tip && repo.headBranch() == "stack" }, "stack never moved")
        XCTAssertEqual(repo.parents(of: "stack"), [grandparent],
                       "the squash is not on “stack two”:\n\(repo.graph("stack"))")
        // The sheet's default message reached git (SquashTests owns how the
        // engine joins messages and keeps the tip's tree).
        XCTAssertEqual(repo.message(of: "stack"), "stack split\n\nstack tip")
        XCTAssertEqual(repo.porcelain(), "")
        app.keepScreenshot("0595-squashed", in: self)

        app.chooseEditMenuItem("Undo Squash")
        repo.assertRestored(to: before, "Undo Squash did not restore stack")
    }

    @MainActor
    func fixupTipThenUndo(_ app: XCUIApplication, _ repo: GitRepo) {
        let before = GitStateSnapshot(repo)
        let beforeGraph = repo.graph("stack")
        let tip = repo.oid("stack")
        let grandparent = repo.oid("stack~2")
        app.selectHistoryRow(subject: HistoryFixture.stackTip)
        app.chooseCommitMenuItem("Fixup with Parent")

        // Fixup moves `stack` twice — `commit --amend --fixup` first, then
        // `rebase --autosquash` — so "stack moved" is not "fixup finished"
        // (measured: the first VM run read the intermediate `fixup!` commit).
        // Wait for the folded result itself.
        XCTAssertTrue(
            repo.wait { repo.oid("stack") != tip && repo.headBranch() == "stack"
                && repo.parents(of: "stack") == [grandparent] },
            "the fold never landed on “stack two” — before:\n\(beforeGraph)\nafter:\n\(repo.graph("stack"))")
        XCTAssertEqual(repo.message(of: "stack"), HistoryFixture.stackSplit,
                       "Fixup did not keep the parent's message")
        XCTAssertEqual(repo.porcelain(), "")
        app.keepScreenshot("0595-fixed-up", in: self)

        app.chooseEditMenuItem("Undo Fixup")
        repo.assertRestored(to: before, "Undo Fixup did not restore stack")
    }
}
