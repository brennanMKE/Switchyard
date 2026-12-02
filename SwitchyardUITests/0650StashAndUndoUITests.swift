// 0650StashAndUndoUITests.swift
//
// #0650 (umbrella #0621, guide §11 decision 50): Stash & Undo. On the
// fixture's "stack": Fixup with Parent, then an edit to s4.txt makes the
// toolbar's Undo refuse; the alert's Stash & Undo undoes the fold and keeps
// the edit in a stash — git is exactly as before the fold, s4.txt is back,
// and stash@{0} holds the edit. Redo brings the fold back and the stash
// stays. A second edit, then the preview popover's Stash & Undo (which
// replaces its Undo button) does the same with a second stash. Light and
// Dark are separate classes: a second launch in one session opens no window
// (#0606).

import XCTest

class Spike0650StashAndUndoSupport: Spike0624UndoPreviewSupport {
    @MainActor
    func checkStashAndUndo(dark: Bool) {
        let path = HistoryFixture.path("fixup")
        let repo = GitRepo(path: path)
        let before = GitStateSnapshot(repo)
        let oldTip = repo.oid("stack")
        let appearance = dark ? "dark" : "light"
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", path, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 60), "the app opened no window")
        let undo = app.buttons.matching(identifier: "toolbar-undo").firstMatch
        let redo = app.buttons.matching(identifier: "toolbar-redo").firstMatch
        let list = app.descendants(matching: .any).matching(identifier: "toolbar-undo-list").firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 30), "the toolbar has no Undo button")

        // One fold: "stack tip" into "stack split".
        app.selectHistoryRow(subject: HistoryFixture.stackTip)
        app.chooseCommitMenuItem("Fixup with Parent")
        XCTAssertTrue(
            repo.wait { repo.oid("stack") != oldTip && repo.subjects("stack").first == HistoryFixture.stackSplit },
            "the fold never landed:\n\(repo.graph("stack"))")
        let folded = repo.oid("stack")
        XCTAssertTrue(waitForLabel(undo, "Undo Fixup"), "the listing never reloaded after the fold")

        // 1. An edit after the fold: Undo refuses; the alert's Stash & Undo
        // undoes the fold and keeps the edit in a stash.
        let edited = path + "/s4.txt"
        XCTAssertNoThrow(try "edited after the fold\n".write(toFile: edited, atomically: true, encoding: .utf8))
        // #0662 (#0432's trap): since #0653 the toolbar's Undo, its list and
        // Redo sit under the "App Background Activity" banner; each click
        // goes past it.
        let alert = app.sheets.firstMatch
        XCTAssertTrue(app.clickPastBanner(undo, until: alert, timeout: 30, name: "undo-refused", test: self),
                      "no refusal alert appeared")
        let stashAndUndo = alert.buttons["Stash & Undo"]
        XCTAssertTrue(stashAndUndo.exists, "the refusal offers no Stash & Undo")
        XCTAssertTrue(alert.buttons["Show Changes"].exists, "Stash & Undo replaced Show Changes")
        keepScreen("0650-alert-\(appearance)")
        stashAndUndo.click()
        XCTAssertTrue(app.waitUntilDisappears(alert, timeout: 10), "the alert stayed open after Stash & Undo")
        repo.assertRestored(to: before, "Stash & Undo did not restore stack and a clean s4.txt")
        // #0673: the refs land before the restore rewinds the stash list and
        // stores this stash back on top (JournalRestore 8d, 8d'), so the
        // list is read only once the traversal has returned -- the toolbar
        // Redo is retitled when the listing reloads after it.
        XCTAssertTrue(waitForLabel(redo, "Redo Fixup"), "the toolbar Redo reads “\(redo.label)” after Stash & Undo")
        XCTAssertEqual(repo.worktreeFile("s4.txt"), "tip", "s4.txt is not the pre-fold file")
        XCTAssertEqual(repo.git("stash", "list").split(separator: "\n").count, 1, "not exactly one stash")
        XCTAssertEqual(repo.git("show", "stash@{0}:s4.txt"), "edited after the fold",
                       "the stash does not hold the edit")
        XCTAssertTrue(repo.git("stash", "list").contains("Changes made after Fixup"),
                      "the stash is not named after the fold: \(repo.git("stash", "list"))")

        // 2. Redo: the fold is back, the edit stays in the stash.
        XCTAssertTrue(
            app.clickPastBanner(redo, until: toolbarButton(app, "toolbar-undo", labelled: "Undo Fixup"),
                                timeout: 30, name: "redo-fixup", test: self),
            "the toolbar Undo reads “\(undo.label)” after Redo, not “Undo Fixup”")
        XCTAssertTrue(repo.wait { repo.oid("stack") == folded }, "Redo did not bring the fold back")
        XCTAssertEqual(repo.worktreeFile("s4.txt"), "tip", "Redo applied the stash")
        XCTAssertEqual(repo.git("stash", "list").split(separator: "\n").count, 1, "Redo changed the stash list")

        // 3. Another edit: the preview's Stash & Undo replaces its Undo.
        XCTAssertTrue(waitForLabel(undo, "Undo Fixup"), "the toolbar Undo reads “\(undo.label)” after Redo")
        XCTAssertNoThrow(try "edited again\n".write(toFile: edited, atomically: true, encoding: .utf8))
        app.dismissBackgroundActivityBanner()
        let popover = openPreview(app, list: list, row: "Fixup “\(HistoryFixture.stackTip)” · just now · you")
        let button = app.buttons["undo-preview-stash-and-undo"]
        XCTAssertTrue(button.waitForExistence(timeout: 30), "the preview offers no Stash & Undo")
        XCTAssertFalse(app.buttons["undo-preview-confirm"].exists, "the preview still offers Undo")
        let warning = app.staticTexts.matching(identifier: "undo-preview-warning").firstMatch
        XCTAssertTrue(text(warning).contains("s4.txt"), "the warning reads “\(text(warning))”")
        XCTAssertFalse(text(warning).contains("Stash them first"), "the warning reads “\(text(warning))”")
        keepScreen("0650-preview-\(appearance)")
        assertPopoverAppearance(popover, dark: dark)
        button.click()
        repo.assertRestored(to: before, "the preview's Stash & Undo did not restore stack")
        // #0673: as in part 1 -- after Redo there was nothing to redo, so
        // "Redo Fixup" means this traversal has returned.
        XCTAssertTrue(waitForLabel(redo, "Redo Fixup"), "the toolbar Redo reads “\(redo.label)” after the preview's Stash & Undo")
        XCTAssertEqual(repo.git("stash", "list").split(separator: "\n").count, 2, "not two stashes")
        XCTAssertEqual(repo.git("show", "stash@{0}:s4.txt"), "edited again", "stash@{0} is not the new edit")
        app.dismissBackgroundActivityBanner()
        assertAppearance(app, of: undo, dark: dark)
    }
}

final class Spike0650StashAndUndoLightUITests: Spike0650StashAndUndoSupport {
    @MainActor
    func testStashAndUndoInLight() { checkStashAndUndo(dark: false) }
}

final class Spike0650StashAndUndoDarkUITests: Spike0650StashAndUndoSupport {
    @MainActor
    func testStashAndUndoInDark() { checkStashAndUndo(dark: true) }
}
