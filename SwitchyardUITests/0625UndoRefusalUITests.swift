// 0625UndoRefusalUITests.swift
//
// #0625 (umbrella #0621, guide §11 decision 50): undo and redo refusals in
// plain words. On the fixture's "stack": Fixup with Parent, then an edit
// to s4.txt makes the toolbar's Undo refuse — the alert names s4.txt, git
// is untouched, and Show Changes opens the Commit view. With the edit put
// back, Undo runs; then another tool (this runner's `git update-ref`) moves
// stack, Redo refuses with "stack was changed outside Switchyard since this
// step (expected …, now …)", git is untouched, and Show in Map selects
// stack's new tip. Light and Dark are separate classes: a second launch in
// one session opens no window (#0606).

import XCTest

class Spike0625UndoRefusalSupport: Spike0613ToolbarUndoSupport {
    @MainActor
    func checkUndoRefusals(dark: Bool) {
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
        let window = app.windows.firstMatch
        let undo = app.buttons.matching(identifier: "toolbar-undo").firstMatch
        let redo = app.buttons.matching(identifier: "toolbar-redo").firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 30), "the toolbar has no Undo button")

        // One fold: "stack tip" into "stack split".
        app.selectHistoryRow(subject: HistoryFixture.stackTip)
        app.chooseCommitMenuItem("Fixup with Parent")
        XCTAssertTrue(
            repo.wait { repo.oid("stack") != oldTip && repo.subjects("stack").first == HistoryFixture.stackSplit },
            "the fold never landed:\n\(repo.graph("stack"))")
        let folded = repo.oid("stack")
        XCTAssertTrue(waitForLabel(undo, "Undo Fixup"), "the listing never reloaded after the fold")

        // 1. An edit made after the fold: Undo is refused, in plain words.
        let edited = path + "/s4.txt"
        XCTAssertNoThrow(try "edited after the fold\n".write(toFile: edited, atomically: true, encoding: .utf8))
        // #0662 (#0432's trap): since #0653 the toolbar's Undo and Redo sit
        // under the "App Background Activity" banner; each click goes past it.
        XCTAssertTrue(app.clickPastBanner(undo, until: app.sheets.firstMatch, timeout: 30,
                                          name: "undo-refused", test: self),
                      "no refusal alert appeared")
        var alert = refusalAlert(app, title: "Couldn’t Undo Fixup")
        XCTAssertTrue(alertText(alert, contains: "These files changed after Fixup, and undoing would overwrite them: s4.txt."),
                      "the refusal does not name s4.txt in plain words")
        XCTAssertFalse(alertText(alert, contains: "Stash"), "the refusal advises a stash, which would not help")
        XCTAssertEqual(repo.oid("stack"), folded, "the refused undo moved stack")
        XCTAssertEqual(repo.worktreeFile("s4.txt"), "edited after the fold", "the refused undo overwrote s4.txt")
        keepScreen("0625-later-changes-\(appearance)")
        alert.buttons["Show Changes"].click()
        XCTAssertTrue(app.waitUntilDisappears(alert, timeout: 10), "the alert stayed open after Show Changes")
        XCTAssertTrue(window.textViews["commit-message"].waitForExistence(timeout: 10),
                      "Show Changes did not open the Commit view")
        XCTAssertTrue(window.buttons["sidebar-commit"].isSelected, "Show Changes did not select the Commit row")

        // Put the edit back and return to the map; Undo now runs.
        XCTAssertNoThrow(try "tip\n".write(toFile: edited, atomically: true, encoding: .utf8))
        XCTAssertTrue(repo.isClean(), "putting s4.txt back left changes: \(repo.porcelain())")
        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(
            app.clickPastBanner(undo, until: toolbarButton(app, "toolbar-redo", labelled: "Redo Fixup"),
                                timeout: 30, name: "undo-fixup", test: self),
            "the toolbar Redo reads “\(redo.label)” after Undo Fixup, not “Redo Fixup”")
        repo.assertRestored(to: before, "Undo Fixup did not restore stack once s4.txt was put back")
        XCTAssertTrue(waitForLabel(redo, "Redo Fixup"), "the toolbar Redo reads “\(redo.label)” after the undo")

        // 2. Another tool moves stack: Redo is refused, naming both values.
        let foreign = repo.oid("stack~1")
        _ = repo.git("update-ref", "refs/heads/stack", foreign)
        XCTAssertTrue(app.clickPastBanner(redo, until: app.sheets.firstMatch, timeout: 30,
                                          name: "redo-refused", test: self),
                      "no refusal alert appeared for Redo")
        alert = refusalAlert(app, title: "Couldn’t Redo Fixup")
        let line = "stack was changed outside Switchyard since this step "
            + "(expected \(oldTip.prefix(7)), now \(foreign.prefix(7)))"
        XCTAssertTrue(alertText(alert, contains: line), "the refusal does not read “\(line)”")
        XCTAssertEqual(repo.oid("stack"), foreign, "the refused redo moved stack")
        keepScreen("0625-moved-outside-\(appearance)")
        alert.buttons["Show in Map"].click()
        XCTAssertTrue(app.waitUntilDisappears(alert, timeout: 10), "the alert stayed open after Show in Map")

        // Show in Map selects stack's new tip: the Detail pane shows its id.
        XCTAssertTrue(window.buttons["sidebar-map"].isSelected, "Show in Map did not show the map")
        let shownOid = app.staticTexts["commit-detail-oid"]
        let selected = NSPredicate(format: "value == %@ OR label == %@",
                                   String(foreign.prefix(12)), String(foreign.prefix(12)))
        XCTAssertTrue(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: selected, object: shownOid)],
                                       timeout: 30) == .completed,
                      "Show in Map did not select stack's tip \(foreign.prefix(12))")
        XCTAssertEqual(repo.oid("stack"), foreign, "Show in Map changed stack")
        app.dismissBackgroundActivityBanner()
        assertAppearance(app, of: undo, dark: dark)
    }

    /// Waits for the refusal alert (a sheet on the window) titled `title`.
    @MainActor
    func refusalAlert(_ app: XCUIApplication, title: String,
                      file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let alert = app.sheets.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 30), "no refusal alert appeared", file: file, line: line)
        XCTAssertTrue(alertText(alert, contains: title), "the alert is not titled “\(title)”",
                      file: file, line: line)
        return alert
    }

    /// Whether any text in `alert` contains `fragment`.
    @MainActor
    func alertText(_ alert: XCUIElement, contains fragment: String) -> Bool {
        alert.staticTexts.matching(NSPredicate(
            format: "value CONTAINS %@ OR label CONTAINS %@", fragment, fragment)).firstMatch.exists
    }

    /// The whole screen: the alert sheet and the window behind it.
    @MainActor
    func keepScreen(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}

final class Spike0625UndoRefusalLightUITests: Spike0625UndoRefusalSupport {
    @MainActor
    func testUndoRefusalsInLight() { checkUndoRefusals(dark: false) }
}

final class Spike0625UndoRefusalDarkUITests: Spike0625UndoRefusalSupport {
    @MainActor
    func testUndoRefusalsInDark() { checkUndoRefusals(dark: true) }
}
