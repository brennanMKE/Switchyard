// 0619CommitViewUITests.swift
//
// #0619 (umbrella #0617, guide §11 decision 50): the Commit view (⌘2) lays
// the Changes view out side by side -- the staged and unstaged file lists in
// a left column, the selected file's diff right of them at full height, the
// composer along the bottom -- while the map's Detail pane keeps the stacked
// form. Line and hunk staging work there exactly as in #0480 and #0444, and
// git's index says so. Light and Dark are separate classes (a second launch
// in one session opens no window); Dark is `-uiTestDarkAppearance` (#0606).
// Each class runs in its own VM clone with a fresh changes fixture.

import XCTest

class Spike0619CommitViewSupport: XCTestCase {
    @MainActor
    func checkCommitView(dark: Bool) throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UITestChangesFixture.repositoryPath, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 60), "the app opened no window")
        let appearance = dark ? "dark" : "light"
        let window = app.windows.firstMatch
        let repo = GitRepo(path: UITestChangesFixture.repositoryPath)
        let tracked = UITestChangesFixture.tracked

        let files = window.descendants(matching: .any)["changes-file-list"]
        let diff = window.descendants(matching: .any)["changes-diff"]
        let message = window.textViews["commit-message"]

        // Map mode: the Detail pane keeps the file lists over the diff.
        let unstagedRow = app.changesRow(tracked, staged: false)
        XCTAssertTrue(unstagedRow.waitForExistence(timeout: 30), "tracked.txt is not listed beside the map")
        XCTAssertTrue(files.exists && diff.exists, "the Changes view has no file-list or diff column")
        XCTAssertLessThanOrEqual(files.frame.maxY, diff.frame.minY + 2,
                                 "beside the map the diff is no longer under the file lists")

        // ⌘2: the Commit view, side by side.
        app.typeKey("2", modifierFlags: .command)
        XCTAssertTrue(window.buttons["sidebar-commit"].waitForExistence(timeout: 10))

        // #0657: measure the columns with a file selected. With none, the
        // diff column holds only the centred "Select a file to see its
        // changes" and `changes-diff` resolves to that one Text (the VM
        // measured y 293.5, 185 × 16: the text, centred in a 441-pt column
        // at y 81), not to the column.
        let row = app.changesRow(tracked, staged: false)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "the Commit view does not list tracked.txt")
        row.click()
        let added2 = app.staticTexts["+line 02 edited"]
        XCTAssertTrue(added2.waitForExistence(timeout: 30), "the Commit view's diff does not show line 2's edit")
        // #0665: `changes-diff` is an `.accessibilityElement(children:
        // .contain)` VStack, and its accessibility frame is the extent of
        // its children, not the column: the VM measured y 86 / height 435
        // against the file list's 81 / 441 in Light and Dark, while the
        // screenshot shows both columns starting under the toolbar. The top
        // child is `DiffOptionsBar`, whose `.padding(.vertical, 4)` puts its
        // Diff Options menu about 5 pt below the column's top. So the top may
        // sit up to `optionsBarInset` below the file list's, and the bottoms
        // (the ScrollView fills the column) must be level.
        let optionsBarInset: CGFloat = 8
        func levelTops() -> Bool {
            diff.frame.minY >= files.frame.minY - 2 && diff.frame.minY <= files.frame.minY + optionsBarInset
        }
        let deadline = Date().addingTimeInterval(10)
        while !(files.exists && diff.exists && files.frame.maxX <= diff.frame.minX + 2
                && levelTops()), Date() < deadline {
            usleep(200_000)
        }
        XCTAssertLessThanOrEqual(files.frame.maxX, diff.frame.minX + 2,
                                 "in the Commit view the diff is not right of the file lists")
        if !levelTops() {
            let tree = XCTAttachment(string: window.debugDescription)
            tree.name = "0619-columns-\(appearance)"
            tree.lifetime = .keepAlways
            add(tree)
        }
        XCTAssertGreaterThanOrEqual(diff.frame.minY, files.frame.minY - 2,
                                    "the diff starts above the file lists")
        XCTAssertLessThanOrEqual(diff.frame.minY, files.frame.minY + optionsBarInset,
                                 "the diff does not start level with the file lists")
        XCTAssertEqual(diff.frame.maxY, files.frame.maxY, accuracy: 2,
                       "the diff does not reach the bottom of the file-list column")
        XCTAssertGreaterThan(diff.frame.width, files.frame.width, "the diff is not the wide column")
        XCTAssertTrue(message.exists, "the Commit view has no composer")
        XCTAssertGreaterThanOrEqual(message.frame.minY, diff.frame.maxY - 1, "the composer is not below the diff")
        XCTAssertGreaterThan(message.frame.width, files.frame.width + diff.frame.width / 2,
                             "the composer does not run along the bottom of both columns")
        let absorb = window.buttons["absorb-staged"]
        XCTAssertTrue(absorb.exists, "Fix Up into Earlier Commits… did not come with the composer (#0628)")
        XCTAssertGreaterThanOrEqual(absorb.frame.minY, diff.frame.maxY - 1, "Fix Up is not in the composer area")

        // Line staging (#0480): select line 2's added line, Stage Lines.
        XCTAssertGreaterThanOrEqual(added2.frame.minX, files.frame.maxX - 2, "the diff text is not in the right column")
        let stageHunk = app.buttons.matching(NSPredicate(format: "title == 'Stage Hunk' OR label == 'Stage Hunk'"))
        let stageLines = app.buttons.matching(NSPredicate(format: "title == 'Stage Lines' OR label == 'Stage Lines'"))
        XCTAssertEqual(stageHunk.count, 2, "tracked.txt's diff should show two hunks")
        app.keepScreenshot("0619-commit-view-\(appearance)", in: self)

        added2.click()
        XCTAssertTrue(stageLines.firstMatch.waitForExistence(timeout: 10), "clicking a line selected nothing")
        stageLines.firstMatch.click()
        XCTAssertTrue(app.changesRow(tracked, staged: true).waitForExistence(timeout: 30),
                      "Stage Lines staged nothing")
        let afterLines = repo.git("diff", "--cached", "--", tracked)
        XCTAssertTrue(afterLines.contains("+line 02 edited"), "the index lacks the staged line: \(afterLines)")
        XCTAssertFalse(afterLines.contains("-line 02"), "Stage Lines staged the unselected removal")
        XCTAssertFalse(afterLines.contains("line 18"), "Stage Lines staged the other hunk")

        // Hunk staging (#0444): line 2's removal is the first unstaged hunk.
        let wait = Date().addingTimeInterval(30)
        while stageHunk.count != 2, Date() < wait { usleep(200_000) }
        XCTAssertEqual(stageHunk.count, 2, "line 2's removal and line 18 should still be unstaged")
        stageHunk.firstMatch.click()
        let hunkDeadline = Date().addingTimeInterval(30)
        while stageHunk.count != 1, Date() < hunkDeadline { usleep(200_000) }
        XCTAssertEqual(stageHunk.count, 1, "Stage Hunk did not stage one hunk")
        let afterHunk = repo.git("diff", "--cached", "--", tracked)
        XCTAssertTrue(afterHunk.contains("-line 02"), "Stage Hunk did not stage line 2's removal: \(afterHunk)")
        XCTAssertFalse(afterHunk.contains("line 18"), "Stage Hunk staged line 18 too")
        let unstaged = repo.git("diff", "--", tracked)
        XCTAssertTrue(unstaged.contains("+line 18 edited"), "line 18 should still be unstaged: \(unstaged)")
        app.keepScreenshot("0619-commit-view-staged-\(appearance)", in: self)

        // ⌘1: back to the map, stacked again.
        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(app.changesRow(tracked, staged: true).waitForExistence(timeout: 10),
                      "⌘1 did not show the Changes view beside the map")
        let back = Date().addingTimeInterval(10)
        while !(files.frame.maxY <= diff.frame.minY + 2), Date() < back { usleep(200_000) }
        XCTAssertLessThanOrEqual(files.frame.maxY, diff.frame.minY + 2,
                                 "back on the map the Changes view is not stacked")
    }
}

final class Spike0619CommitViewLightUITests: Spike0619CommitViewSupport {
    @MainActor
    func testCommitViewIsSideBySideAndStagesInLight() throws { try checkCommitView(dark: false) }
}

final class Spike0619CommitViewDarkUITests: Spike0619CommitViewSupport {
    @MainActor
    func testCommitViewIsSideBySideAndStagesInDark() throws { try checkCommitView(dark: true) }
}
