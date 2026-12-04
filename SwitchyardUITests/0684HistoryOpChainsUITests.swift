// 0684HistoryOpChainsUITests.swift
//
// #0684 (umbrella #0678): the Commit-menu history operations of #0594-#0598
// run as chains — one app launch per fixture shape — instead of one class
// and one launch per operation. Every step still drives its operation from
// the menu, asserts git's state, chooses Edit ▸ Undo <title>, and asserts
// the repository is back (`assertRestored`), so the next step starts from
// the fixture's state. The steps live beside their issues' notes, in
// 0594ReplayUITests.swift … 0598RefsHereUITests.swift.
//
// Engine results the steps no longer assert (each op's tip-tree identity,
// Split's second half) are owned by YardKit's SquashTests, RewriteTests and
// SplitTests; a step asserts what the UI decides: which commit, which
// sheet input, and that Undo puts it all back.

import XCTest

/// A chain of history operations in one launch. A failed step stops the
/// chain: the repository is then not at the fixture's state, and every
/// later step would fail for that reason rather than its own.
class HistoryOpChainSpike: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    /// Runs `step` as a named activity, so a failure's log and result
    /// bundle say which operation of the chain it was.
    @MainActor
    func step(_ name: String, _ body: () -> Void) {
        XCTContext.runActivity(named: name) { _ in body() }
    }
}

/// On `main`: Cherry-Pick, Revert, Set Branch Tip, then Create Branch and
/// Add Tag — last, because their Undos leave the ref they made (#0600).
final class Spike0684MainOpsUITests: HistoryOpChainSpike {
    @MainActor
    func testEveryMainOperationThenItsUndoInOneLaunch() {
        let repo = GitRepo(path: HistoryFixture.path("main-ops"))
        let app = XCUIApplication()
        app.launchWithHistoryFixture("main-ops")
        step("Cherry-Pick") { cherryPickThenUndo(app, repo) }
        step("Revert") { revertThenUndo(app, repo) }
        step("Set Branch Tip") { setBranchTipThenUndo(app, repo) }
        step("Create Branch and Add Tag") { createBranchAndTagThenUndo(app, repo) }
    }
}

/// On `stack`: the seven single-commit rewrites, ordered so no two steps in
/// a row select the same subject (two, tip, two, tip, two, split, two).
final class Spike0684StackOpsUITests: HistoryOpChainSpike {
    @MainActor
    func testEveryStackRewriteThenItsUndoInOneLaunch() {
        let repo = GitRepo(path: HistoryFixture.path("stack-ops"))
        let app = XCUIApplication()
        app.launchWithHistoryFixture("stack-ops")
        step("Swap with Parent") { swapWithParentThenUndo(app, repo) }
        step("Squash with Parent") { squashThenUndo(app, repo) }
        step("Swap with Child") { swapWithChildThenUndo(app, repo) }
        step("Fixup with Parent") { fixupTipThenUndo(app, repo) }
        step("Delete Commit") { deleteThenUndo(app, repo) }
        step("Split") { splitThenUndo(app, repo) }
        step("Edit Message") { editMessageThenUndo(app, repo) }
    }
}
