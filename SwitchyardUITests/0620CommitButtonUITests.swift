// 0620CommitButtonUITests.swift
//
// #0620 (umbrella #0617, guide §11 decision 50): Commit is the prominent
// button and names the branch it commits to; Discard All… is no longer a
// top-level button but an item of the Changes header's ⋯ menu. Checked
// beside the map and in the Commit view (⌘2), and the menu's item still
// discards: git's status says so. Light and Dark are separate classes (a
// second launch in one session opens no window); Dark is
// `-uiTestDarkAppearance` (#0606). Each class runs in its own VM clone with
// a fresh changes fixture.

import XCTest

class Spike0620CommitButtonSupport: XCTestCase {
    @MainActor
    func checkCommitButton(dark: Bool) throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UITestChangesFixture.repositoryPath, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 60), "the app opened no window")
        let appearance = dark ? "dark" : "light"
        let window = app.windows.firstMatch
        let repo = GitRepo(path: UITestChangesFixture.repositoryPath)

        let staged = app.changesRow(UITestChangesFixture.staged, staged: true)
        XCTAssertTrue(staged.waitForExistence(timeout: 30), "staged.txt is not listed as staged")

        // Beside the map: the button names the branch, Discard All… is not
        // a button of its own.
        let commit = window.buttons["commit-button"]
        XCTAssertTrue(commit.waitForExistence(timeout: 10), "no Commit button")
        XCTAssertEqual(commit.label, UITestChangesFixture.commitTitle, "the Commit button does not name the branch")
        let topLevelDiscard = window.buttons.matching(
            NSPredicate(format: "label == 'Discard All…' OR title == 'Discard All…'"))
        XCTAssertEqual(topLevelDiscard.count, 0, "Discard All… is still a top-level button")
        let more = window.menuButtons["changes-more-menu"]
        XCTAssertTrue(more.exists, "the Changes header has no ⋯ menu")

        // ⌘2: the Commit view has the same button and menu.
        app.typeKey("2", modifierFlags: .command)
        XCTAssertTrue(window.buttons["sidebar-commit"].waitForExistence(timeout: 10))
        XCTAssertTrue(commit.waitForExistence(timeout: 10), "the Commit view has no Commit button")
        XCTAssertEqual(commit.label, UITestChangesFixture.commitTitle)
        XCTAssertEqual(topLevelDiscard.count, 0, "Discard All… is a top-level button in the Commit view")
        app.keepScreenshot("0620-commit-button-\(appearance)", in: self)

        // The menu's Discard All… asks, then discards every unstaged file
        // and leaves the staged one.
        XCTAssertTrue(more.waitForExistence(timeout: 10), "the Commit view has no ⋯ menu")
        more.click()
        let item = app.menuItems["Discard All…"]
        XCTAssertTrue(item.waitForExistence(timeout: 10), "the ⋯ menu has no Discard All…")
        app.keepScreenshot("0620-more-menu-\(appearance)", in: self)
        item.click()
        let discard = window.buttons.matching(NSPredicate(format: "label == 'Discard' OR title == 'Discard'")).firstMatch
        XCTAssertTrue(discard.waitForExistence(timeout: 10), "Discard All… asked nothing")
        discard.click()
        let tracked = app.changesRow(UITestChangesFixture.tracked, staged: false)
        XCTAssertTrue(app.waitUntilDisappears(tracked, timeout: 30), "tracked.txt is still changed")
        let status = repo.git("status", "--porcelain")
        XCTAssertEqual(status.trimmingCharacters(in: .whitespacesAndNewlines),
                       "M  \(UITestChangesFixture.staged)",
                       "Discard All… left more than the staged file: \(status)")
    }
}

final class Spike0620CommitButtonLightUITests: Spike0620CommitButtonSupport {
    @MainActor
    func testCommitButtonNamesTheBranchAndDiscardAllIsInAMenuInLight() throws { try checkCommitButton(dark: false) }
}

final class Spike0620CommitButtonDarkUITests: Spike0620CommitButtonSupport {
    @MainActor
    func testCommitButtonNamesTheBranchAndDiscardAllIsInAMenuInDark() throws { try checkCommitButton(dark: true) }
}
