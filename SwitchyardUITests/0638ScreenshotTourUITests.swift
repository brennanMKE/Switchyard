// 0638ScreenshotTourUITests.swift
//
// #0638 (umbrella #0637, guide §11 decision 50): the screenshot tour. One
// launch walks the app over a real repository (Batty, by default) that
// scripts/screenshot-tour-vm.sh exports and
// scripts/uitest-fixtures/make-tour-fixture.sh prepares in the guest, and
// keeps one window screenshot per screen, named `tour-<screen>`. The script
// turns them into <output>/{light,dark}/NN-name.png. Light and Dark are
// separate classes — a second launch in one session opens no window
// (#0606) — and Dark is the app's `-uiTestDarkAppearance` launch flag.
//
// A tour is for looking at, so it keeps going when a step fails
// (`continueAfterFailure`): every screen is still captured, the failure is
// still reported, and a broken step shows up as a wrong picture rather than
// as twelve missing ones. When the UI changes (M10 moves the Commit view,
// Blame and File History), update the step, not the screen list.

import XCTest

/// The tour repository make-tour-fixture.sh writes — keep the two in sync.
enum TourFixture {
    /// The guest directory holding the one toured repository.
    static let directory = "/Users/admin/tour"
    /// The HEAD branch's two tour commits, oldest first, and the branch
    /// whose commit conflicts with them.
    static let addSubject = "tour: add TOUR.md"
    static let tipSubject = "tour: tighten TOUR.md"
    static let conflictSubject = "tour: conflicting TOUR.md"
    /// Edited and staged; edited and not staged.
    static let staged = "AGENTS.md"
    static let unstaged = "CLAUDE.md"

    /// The repository's path: the one directory under `directory`.
    static func repositoryPath() -> String {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory)) ?? []
        return names.sorted().first.map { "\(directory)/\($0)" } ?? "\(directory)/missing"
    }
}

class Spike0638TourSupport: XCTestCase {
    /// The screens, in order — scripts/screenshot-tour-vm.sh's TOUR_SCREENS.
    enum Screen: String, CaseIterable {
        case map = "01-map"
        case unstagedDiff = "02-unstaged-diff"
        case stagedDiffAndComposer = "03-staged-diff-and-composer"
        case fileHistory = "04-file-history"
        case blame = "05-blame"
        case sidebarStashesAndTags = "06-sidebar-stashes-and-tags"
        case stashSheet = "07-stash-sheet"
        case commitBubbleAndDetail = "08-commit-bubble-and-detail"
        case commitChangesWindow = "09-commit-changes-window"
        case mapAfterFixup = "10-map-after-fixup"
        case mapAfterUndo = "11-map-after-undo"
        case conflictAlert = "12-conflict-alert"
        case conflictHeader = "13-conflict-header"
    }

    /// Every screen captured so far, so the end of the tour can check none
    /// was skipped.
    var captured: [Screen] = []

    /// Keeps `window`'s screenshot as `tour-<screen>`.
    @MainActor
    func capture(_ screen: Screen, _ window: XCUIElement) {
        let shot = XCTAttachment(screenshot: window.screenshot())
        shot.name = "tour-\(screen.rawValue)"
        shot.lifetime = .keepAlways
        add(shot)
        captured.append(screen)
    }

    @MainActor
    func runTour(dark: Bool) {
        continueAfterFailure = true
        let path = TourFixture.repositoryPath()
        let repo = GitRepo(path: path)
        let tip = repo.oid("HEAD")
        let parent = repo.oid("HEAD~1")
        let grandparent = repo.oid("HEAD~2")
        XCTAssertEqual(repo.message(of: "HEAD"), TourFixture.tipSubject, "the tour fixture is not at \(path)")

        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", path, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitFast(timeout: 60), "the app opened no window")

        // 01: the map, with the working copy's changes listed beside it.
        XCTAssertTrue(app.historyRows(containing: TourFixture.tipSubject).firstMatch.waitFast(timeout: 60),
                      "the map never showed “\(TourFixture.tipSubject)”")
        capture(.map, window)

        // 02: the unstaged file's diff.
        let workingRow = app.buttons["working-changes-row"]
        if workingRow.exists { workingRow.click() }
        let unstaged = app.changesRow(TourFixture.unstaged, staged: false)
        XCTAssertTrue(unstaged.waitFast(timeout: 30), "no unstaged \(TourFixture.unstaged) row")
        unstaged.click()
        XCTAssertTrue(app.text(containing: "Tour unstaged line").waitFast(timeout: 30),
                      "the unstaged diff did not show")
        capture(.unstagedDiff, window)

        // 03: the staged file's diff, and a message in the composer.
        let staged = app.changesRow(TourFixture.staged, staged: true)
        XCTAssertTrue(staged.waitFast(timeout: 30), "no staged \(TourFixture.staged) row")
        staged.click()
        XCTAssertTrue(app.text(containing: "Tour staged line").waitFast(timeout: 30),
                      "the staged diff did not show")
        let editor = app.textViews["commit-message"]
        if editor.waitFast(timeout: 10) {
            editor.click()
            editor.typeText("Tighten the agent guide wording")
        } else {
            XCTFail("no commit message editor")
        }
        capture(.stagedDiffAndComposer, window)

        // 04: the unstaged file's history.
        unstaged.rightClick()
        let showHistory = app.menuItems["Show History"]
        if showHistory.waitFast(timeout: 10) {
            showHistory.click()
        } else {
            XCTFail("the row's menu has no Show History")
            app.typeKey(.escape, modifierFlags: [])
        }
        XCTAssertTrue(app.fileInspectorPath().waitFast(timeout: 30), "Show History opened no inspector")
        capture(.fileHistory, window)

        // 05: its blame, then back.
        // #0662: the Blame segment is at {908, 102}, under the "App
        // Background Activity" banner (#0432) -- the M10 tour's click opened
        // System Settings. Click past it, as #0660 does for 0520's spike.
        let blameSegment = window.radioButtons["Blame"]
        XCTAssertTrue(blameSegment.waitFast(timeout: 10), "no Blame segment")
        XCTAssertTrue(app.clickPastBanner(blameSegment, until: app.text(containing: "Not Committed Yet"),
                                          timeout: 60, name: "tour-blame", test: self),
                      "the blame shows no uncommitted line")
        capture(.blame, window)
        let close = app.buttons["file-inspector-close"]
        if close.exists { close.click() }

        // 06: the sidebar's stashes and tags — Branches collapsed so the
        // sections below it are on screen.
        toggleSidebarSection(app, "Branches")
        toggleSidebarSection(app, "Tags")
        XCTAssertTrue(app.text(containing: "tour stash").waitFast(timeout: 30),
                      "the sidebar lists no “tour stash”")
        capture(.sidebarStashesAndTags, window)

        // 07: Stash Changes… — the tree must be clean before the merge.
        let stash = app.buttons["stash-changes"]
        if workingRow.exists { workingRow.click() }
        XCTAssertTrue(stash.waitFast(timeout: 30), "no Stash Changes…")
        stash.click()
        let stashMessage = app.textFields["stash-message"]
        if stashMessage.waitFast(timeout: 10) {
            stashMessage.click()
            stashMessage.typeText("tour working copy")
        } else {
            XCTFail("Stash Changes… opened no sheet")
        }
        capture(.stashSheet, window)
        app.buttons["stash-confirm"].click()
        XCTAssertTrue(repo.wait { repo.isClean() }, "Stash left the working tree dirty: \(repo.porcelain())")
        // #0697: git cleans the tree before the app reloads, and the
        // "Stashing…" line above the map is still up. When it goes, every
        // map row moves up 25 pt — the tour's double-click on the tip was
        // aimed with the line up and landed, after it went, on the parent.
        // Wait for the line to clear, as #0675 does after the fold.
        XCTAssertTrue(app.waitUntilDisappears(app.text(containing: "Stashing"), timeout: 60),
                      "“Stashing…” never cleared")

        // 08: the tip's bubble and detail.
        app.selectHistoryRow(subject: TourFixture.tipSubject)
        XCTAssertTrue(app.staticTexts["map-bubble-subject"].waitFast(timeout: 10), "no bubble on the tip")
        capture(.commitBubbleAndDetail, window)

        // 09: its changes window, then closed.
        let tipRow = app.historyRows(containing: TourFixture.tipSubject).firstMatch
        tipRow.doubleClick()
        let changesWindow = app.windows.matching(NSPredicate(
            format: "title CONTAINS %@", TourFixture.tipSubject)).firstMatch
        if changesWindow.waitFast(timeout: 30) {
            capture(.commitChangesWindow, changesWindow)
            changesWindow.typeKey("w", modifierFlags: .command)
            XCTAssertTrue(app.waitUntilDisappears(changesWindow, timeout: 10), "⌘W left the changes window open")
        } else {
            XCTFail("double-clicking the tip opened no changes window")
            capture(.commitChangesWindow, window)
        }

        // 10: Fixup with Parent from the bubble folds the tip into its parent.
        app.selectHistoryRow(subject: TourFixture.tipSubject)
        let fixup = window.buttons["map-bubble-fixupIntoParent"]
        XCTAssertTrue(fixup.waitFast(timeout: 10), "the bubble has no Fixup button")
        fixup.click()
        XCTAssertTrue(
            repo.wait { repo.oid("HEAD") != tip && repo.parents(of: "HEAD") == [grandparent] },
            "the fixup never landed")
        XCTAssertEqual(repo.message(of: "HEAD"), TourFixture.addSubject, "the fixup did not keep the parent's message")
        XCTAssertTrue(app.historyRows(containing: TourFixture.addSubject).firstMatch.waitFast(timeout: 30),
                      "the map never showed the folded commit")
        // #0675: git lands the fold before the app reloads, and the parent's
        // row was on the map before the fold — the Dark tour captured
        // "Folding into parent…" over the old tip. Wait for the busy line to
        // go, the toolbar to offer Undo Fixup, and the old tip's row to leave
        // the map, so the picture is the state after the fold.
        XCTAssertTrue(app.waitUntilDisappears(app.text(containing: "Folding into parent…"), timeout: 60),
                      "“Folding into parent…” never cleared")
        let undoFixup = app.buttons.matching(NSPredicate(
            format: "identifier == %@ AND label == %@", "toolbar-undo", "Undo Fixup")).firstMatch
        XCTAssertTrue(undoFixup.waitFast(timeout: 30), "the toolbar Undo never read “Undo Fixup”")
        XCTAssertTrue(app.waitUntilDisappears(app.historyRows(containing: TourFixture.tipSubject).firstMatch,
                                              timeout: 30),
                      "the map still shows “\(TourFixture.tipSubject)” after the fold")
        capture(.mapAfterFixup, window)

        // 11: the toolbar's Undo puts both commits back.
        let undo = app.buttons.matching(identifier: "toolbar-undo").firstMatch
        XCTAssertTrue(undo.waitFast(timeout: 30), "the toolbar has no Undo")
        undo.click()
        XCTAssertTrue(repo.wait { repo.oid("HEAD") == tip && repo.oid("HEAD~1") == parent },
                      "Undo did not restore the tip")
        XCTAssertTrue(app.historyRows(containing: TourFixture.tipSubject).firstMatch.waitFast(timeout: 30),
                      "the map never showed the restored tip")
        capture(.mapAfterUndo, window)

        // 12–13: merging the conflicting branch stops on TOUR.md.
        app.selectHistoryRow(subject: TourFixture.conflictSubject)
        app.chooseCommitMenuItem("Merge into Current Branch")
        XCTAssertTrue(repo.wait { repo.isMidMerge() }, "no merge in progress: MERGE_HEAD never appeared")
        XCTAssertEqual(repo.conflictedPaths(), ["TOUR.md"])
        XCTAssertTrue(app.staticTexts["Couldn’t Merge Branch"].waitFast(timeout: 30),
                      "no “Couldn’t Merge Branch” alert")
        capture(.conflictAlert, window)
        app.dismissAlert()
        XCTAssertTrue(app.windowButton("Abort").waitFast(timeout: 30), "the header shows no Abort")
        capture(.conflictHeader, window)

        XCTAssertEqual(captured, Screen.allCases, "the tour skipped or reordered a screen")
    }

    /// Clicks a sidebar section header's disclosure triangle (#0386's route:
    /// hover the header cell, tap the control element).
    @MainActor
    func toggleSidebarSection(_ app: XCUIApplication, _ title: String) {
        let sidebar = app.outlines.matching(
            NSPredicate(format: "label == 'Sidebar' OR identifier == 'Sidebar'")).firstMatch
        let header = sidebar.cells.containing(NSPredicate(format: "label == %@", title)).firstMatch
        let disclosure = header.disclosureTriangles.firstMatch
        guard disclosure.waitFast(timeout: 10) else {
            XCTFail("the sidebar's \(title) section has no disclosure control")
            return
        }
        header.hover()
        disclosure.tap()
    }
}

final class Spike0638TourLightUITests: Spike0638TourSupport {
    @MainActor
    func testTheTourInLight() { runTour(dark: false) }
}

final class Spike0638TourDarkUITests: Spike0638TourSupport {
    @MainActor
    func testTheTourInDark() { runTour(dark: true) }
}
