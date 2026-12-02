// 0628AbsorbUITests.swift
//
// #0628 (umbrella #0621, guide §11 decision 50): the Changes view's Fix Up
// into Earlier Commits… shows which commit receives which staged hunk,
// then folds it there as one journal entry, and Edit ▸ Undo Absorb puts
// the branch and the index back. The fixture copies `absorb-light` and
// `absorb-dark` (scripts/uitest-fixtures/make-history-ops-fixture.sh) are
// on `stack` with s1.txt — "stack one"'s file — changed and staged. The
// assertions read git, not only the screen. Light and Dark are separate
// classes: a second launch in one session opens no window (#0606).

import XCTest

class Spike0628AbsorbSupport: XCTestCase {
    @MainActor
    func checkAbsorb(copy: String, dark: Bool) {
        let repo = GitRepo(path: HistoryFixture.path(copy))
        XCTAssertEqual(repo.headBranch(), "stack", "the fixture copy is not on stack")
        XCTAssertEqual(repo.porcelain(), "M  s1.txt", "the fixture did not stage s1.txt")
        XCTAssertEqual(repo.subjects("stack"), HistoryFixture.stackSubjects + [
            HistoryFixture.mainTipSubject, HistoryFixture.mainThreeSubject,
            HistoryFixture.sharedSubject, HistoryFixture.rootSubject])
        let before = GitStateSnapshot(repo)
        let subjectsBefore = repo.subjects("stack")
        let tipBefore = repo.oid("stack")
        let base = repo.oid("stack~4")
        let target = repo.oid("stack~3")
        let pathsBefore = repo.lsTree("stack")

        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", HistoryFixture.path(copy), "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 60), "the app opened no window")
        XCTAssertTrue(app.changesRow("s1.txt", staged: true).waitForExistence(timeout: 30),
                      "the Changes view does not list s1.txt as staged")

        // The button opens the preview: one hunk, into "stack one".
        let button = app.buttons["absorb-staged"]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "the Changes view has no Fix Up into Earlier Commits…")
        XCTAssertTrue(button.isEnabled, "Fix Up into Earlier Commits… is disabled with a change staged")
        button.click()
        let summary = app.staticTexts["absorb-summary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 30), "the sheet showed no plan")
        XCTAssertEqual(text(summary), "1 staged hunk will be folded into 1 earlier commit.")
        let targetRow = app.descendants(matching: .any)
            .matching(identifier: "absorb-target-\(target.prefix(7))").firstMatch
        XCTAssertTrue(targetRow.exists, "the preview does not name “stack one” (\(target.prefix(7)))")
        // The header row is one combined element, so the subject is in that
        // element's label or value rather than a static text titled
        // "stack one" (#0658). Read it client-side: a `value CONTAINS`
        // predicate over `.any` throws on non-string values (#0399).
        let shown = targetRow.label + " " + ((targetRow.value as? String) ?? "")
        let subjectText = app.staticTexts.matching(NSPredicate(
            format: "value == %@ OR label == %@", HistoryFixture.stackOne, HistoryFixture.stackOne)).firstMatch
        XCTAssertTrue(shown.contains(HistoryFixture.stackOne) || subjectText.exists,
                      "the preview does not show “stack one”; the target row reads “\(shown)”")
        XCTAssertEqual(repo.oid("stack"), tipBefore, "the preview rewrote the branch")
        XCTAssertEqual(repo.porcelain(), "M  s1.txt", "the preview changed the index")
        app.keepScreenshot(dark ? "0628-preview-dark" : "0628-preview-light", in: self)

        let confirm = app.buttons["absorb-confirm"]
        XCTAssertEqual(confirm.label, "Fix Up 1 Hunk")
        confirm.click()

        // Git after the fix-up: same four commits, s1.txt's change inside
        // "stack one", nothing left staged.
        // Absorb commits "fixup! stack one" and then rebases; stack moves and
        // the index empties at the first step, so wait for the subjects too
        // (#0658: the Dark run read git between the two).
        XCTAssertTrue(repo.wait { repo.oid("stack") != tipBefore && repo.porcelain().isEmpty
                                  && repo.subjects("stack") == subjectsBefore },
                      "the fix-up never landed: \(repo.porcelain())")
        XCTAssertEqual(repo.headBranch(), "stack")
        XCTAssertEqual(repo.subjects("stack"), subjectsBefore, "the fix-up added or lost a commit")
        XCTAssertEqual(repo.oid("stack~4"), base, "the commits below the target moved")
        XCTAssertEqual(repo.message(of: "stack~3"), HistoryFixture.stackOne)
        XCTAssertEqual(repo.fileContents(at: "s1.txt", rev: "stack~3"), "one absorbed",
                       "s1.txt's change is not in “stack one”")
        XCTAssertEqual(repo.fileContents(at: "s1.txt", rev: "stack"), "one absorbed")
        XCTAssertEqual(repo.lsTree("stack"), pathsBefore)
        XCTAssertEqual(repo.worktreeFile("s1.txt"), "one absorbed")
        XCTAssertTrue(app.staticTexts["Working tree clean"].waitForExistence(timeout: 30),
                      "the Changes view still lists changes")
        XCTAssertFalse(app.staticTexts["Couldn’t Fix Up"].exists, "the fix-up failed")
        app.keepScreenshot(dark ? "0628-absorbed-dark" : "0628-absorbed-light", in: self)

        // Edit ▸ Undo Absorb: the branch and the staged change come back.
        app.chooseEditMenuItem("Undo Absorb")
        repo.assertRestored(to: before, "Undo Absorb did not restore stack and the index")
        XCTAssertEqual(repo.fileContents(at: "s1.txt", rev: "stack~3"), "one")
        XCTAssertTrue(app.changesRow("s1.txt", staged: true).waitForExistence(timeout: 30),
                      "after Undo the Changes view does not list s1.txt as staged")
        app.keepScreenshot(dark ? "0628-undone-dark" : "0628-undone-light", in: self)
    }

    func text(_ element: XCUIElement) -> String {
        guard element.exists else { return "" }
        if let value = element.value as? String, !value.isEmpty { return value }
        return element.label
    }
}

final class Spike0628AbsorbLightUITests: Spike0628AbsorbSupport {
    @MainActor
    func testFixUpFoldsTheStagedHunkIntoItsCommitAndUndoRestoresIt() {
        checkAbsorb(copy: "absorb-light", dark: false)
    }
}

final class Spike0628AbsorbDarkUITests: Spike0628AbsorbSupport {
    @MainActor
    func testFixUpFoldsTheStagedHunkIntoItsCommitAndUndoRestoresIt() {
        checkAbsorb(copy: "absorb-dark", dark: true)
    }
}
