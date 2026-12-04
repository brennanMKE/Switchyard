// 0594ReplayUITests.swift
//
// #0594: Cherry-Pick and Revert from the Commit menu, checked against git,
// then taken back with Edit ▸ Undo. #0684: each is one step of
// Spike0684MainOpsUITests' chain, on the `main-ops` fixture copy, rather
// than a class (and an app launch) of its own.

import XCTest

extension HistoryOpChainSpike {
    @MainActor
    func cherryPickThenUndo(_ app: XCUIApplication, _ repo: GitRepo) {
        let before = GitStateSnapshot(repo)
        let mainTip = repo.oid("main")
        app.selectHistoryRow(subject: HistoryFixture.pickSubject)
        app.chooseCommitMenuItem("Cherry-Pick")

        XCTAssertTrue(repo.wait { repo.oid("main") != mainTip }, "main never moved")
        XCTAssertEqual(repo.parents(of: "main"), [mainTip])
        XCTAssertEqual(repo.subjects("main").first, HistoryFixture.pickSubject)
        XCTAssertEqual(repo.worktreeFile("pick.txt"), "picked")
        XCTAssertEqual(repo.porcelain(), "")
        app.keepScreenshot("0594-picked", in: self)

        app.chooseEditMenuItem("Undo Cherry-Pick")
        repo.assertRestored(to: before, "Undo Cherry-Pick did not restore main")
        XCTAssertNil(repo.worktreeFile("pick.txt"))
    }

    @MainActor
    func revertThenUndo(_ app: XCUIApplication, _ repo: GitRepo) {
        let before = GitStateSnapshot(repo)
        let mainTip = repo.oid("main")
        app.selectHistoryRow(subject: HistoryFixture.mainThreeSubject)
        app.chooseCommitMenuItem("Revert")

        XCTAssertTrue(repo.wait { repo.oid("main") != mainTip }, "main never moved")
        XCTAssertEqual(repo.parents(of: "main"), [mainTip])
        XCTAssertEqual(repo.subjects("main").first, "Revert \"\(HistoryFixture.mainThreeSubject)\"")
        XCTAssertNil(repo.worktreeFile("main3.txt"))
        XCTAssertEqual(repo.porcelain(), "")
        app.keepScreenshot("0594-reverted", in: self)

        app.chooseEditMenuItem("Undo Revert")
        repo.assertRestored(to: before, "Undo Revert did not restore main")
        XCTAssertEqual(repo.worktreeFile("main3.txt"), "main three")
    }
}
