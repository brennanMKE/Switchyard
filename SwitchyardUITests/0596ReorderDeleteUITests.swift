// 0596ReorderDeleteUITests.swift
//
// #0596: Swap with Parent, Swap with Child and Delete Commit… from the
// Commit menu, checked against git, then taken back with Edit ▸ Undo.
// #0684: steps of Spike0684StackOpsUITests' chain. The chain orders its
// steps so no two in a row select the same subject, and selectHistoryRow
// re-taps a row an Undo's refresh replaced — the one-in-four "Tapping the
// “stack two” row did not select it" that once kept these one per launch.

import XCTest

extension HistoryOpChainSpike {
    @MainActor
    func swapWithParentThenUndo(_ app: XCUIApplication, _ repo: GitRepo) {
        let before = GitStateSnapshot(repo)
        let tip = repo.oid("stack")
        app.selectHistoryRow(subject: HistoryFixture.stackTwo)
        app.chooseCommitMenuItem("Swap with Parent")

        XCTAssertTrue(repo.wait { repo.oid("stack") != tip && repo.headBranch() == "stack" },
                      "Swap with Parent never moved stack")
        XCTAssertEqual(Array(repo.subjects("stack").prefix(4)),
                       ["stack tip", "stack split", "stack one", "stack two"])
        XCTAssertEqual(repo.porcelain(), "")
        app.keepScreenshot("0596-swapped-parent", in: self)

        app.chooseEditMenuItem("Undo Move Commit")
        repo.assertRestored(to: before, "Undo Move Commit did not restore stack")
    }

    @MainActor
    func swapWithChildThenUndo(_ app: XCUIApplication, _ repo: GitRepo) {
        let before = GitStateSnapshot(repo)
        let tip = repo.oid("stack")
        app.selectHistoryRow(subject: HistoryFixture.stackTwo)
        app.chooseCommitMenuItem("Swap with Child")

        XCTAssertTrue(repo.wait { repo.oid("stack") != tip && repo.headBranch() == "stack" },
                      "Swap with Child never moved stack")
        XCTAssertEqual(Array(repo.subjects("stack").prefix(4)),
                       ["stack tip", "stack two", "stack split", "stack one"])
        XCTAssertEqual(repo.porcelain(), "")
        app.keepScreenshot("0596-swapped-child", in: self)

        app.chooseEditMenuItem("Undo Move Commit")
        repo.assertRestored(to: before, "Undo Move Commit did not restore stack")
    }

    @MainActor
    func deleteThenUndo(_ app: XCUIApplication, _ repo: GitRepo) {
        let before = GitStateSnapshot(repo)
        let tip = repo.oid("stack")
        app.selectHistoryRow(subject: HistoryFixture.stackTwo)
        app.chooseCommitMenuItem("Delete Commit…")
        let confirm = app.windowButton("Delete Commit")
        XCTAssertTrue(confirm.waitFast(timeout: 10), "no Delete Commit confirmation")
        app.keepScreenshot("0596-delete-confirm", in: self)
        confirm.click()

        XCTAssertTrue(repo.wait { repo.oid("stack") != tip && repo.headBranch() == "stack" }, "stack never moved")
        XCTAssertEqual(Array(repo.subjects("stack").prefix(4)),
                       ["stack tip", "stack split", "stack one", HistoryFixture.mainTipSubject])
        XCTAssertNil(repo.worktreeFile("s2.txt"))
        XCTAssertEqual(repo.porcelain(), "")
        app.keepScreenshot("0596-deleted", in: self)

        app.chooseEditMenuItem("Undo Delete Commit")
        repo.assertRestored(to: before, "Undo Delete Commit did not restore stack")
        XCTAssertEqual(repo.worktreeFile("s2.txt"), "two")
    }
}
