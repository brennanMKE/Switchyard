// 0633ToolbarUITests.swift
//
// #0633 (umbrella #0632, guide §11 decision 50): the toolbar leads with a
// branch control — "remote-main ▾  ↑1 ↓1 diverged from origin" — and Pull
// and Push carry their counts ("Pull ↓1", "Push ↑1"); Open… is last. The
// remote fixture's toolbar-repo is already fetched, so nothing here touches
// the network. Light also chooses `toolbar-side` from the branch menu,
// reads HEAD with git, then clicks the toolbar's Undo and reads it again.
// Dark is read-only, so the order the two classes run in does not matter.
// Each appearance is its own class: a second launch in one session opens
// no window (#0613).

import XCTest

class Spike0633ToolbarSupport: Spike0613ToolbarUndoSupport {
    @MainActor
    func checkToolbar(dark: Bool) {
        let repo = GitRepo(path: UITestRemoteFixture.toolbarRepository)
        XCTAssertEqual(repo.headBranch(), UITestRemoteFixture.branch, "the fixture does not start on remote-main")
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UITestRemoteFixture.toolbarRepository, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 60), "the app opened no window")

        let branch = app.descendants(matching: .any).matching(identifier: "toolbar-branch").firstMatch
        XCTAssertTrue(branch.waitForExistence(timeout: 30), "the toolbar has no branch control")
        XCTAssertTrue(waitForText(branch, UITestRemoteFixture.branch),
                      "the branch control reads “\(branch.label)”, not remote-main")
        XCTAssertTrue(app.text(containing: "↑1 ↓1 diverged from origin").waitForExistence(timeout: 30),
                      "the toolbar does not say remote-main is 1 ahead, 1 behind origin")
        let pull = app.remoteButton("pull")
        let push = app.remoteButton("push")
        XCTAssertTrue(waitForLabel(pull, "Pull ↓1"), "Pull reads “\(pull.label)”, not “Pull ↓1”")
        XCTAssertTrue(waitForLabel(push, "Push ↑1"), "Push reads “\(push.label)”, not “Push ↑1”")
        XCTAssertTrue(waitForLabel(app.remoteButton("fetch"), "Fetch"), "Fetch is not labelled")

        // Open… moved from first to last: right of Push. #0664: since #0653
        // both are icon-only and abut -- Push ends at x 976 where Open…
        // starts (976…1020, `ToolbarLayout.openIconOnlyWidth` 44 and
        // `trailingInset` 4) -- so a shared edge is "after"; 1 pt of slack
        // absorbs rounding. Order is what is checked, not a gap.
        let open = app.buttons.matching(identifier: "toolbar-open").firstMatch
        XCTAssertTrue(open.exists, "the toolbar has no Open… button")
        XCTAssertGreaterThanOrEqual(open.frame.minX, push.frame.maxX - 1, "Open… is not after Push")
        XCTAssertLessThanOrEqual(branch.frame.maxX, pull.frame.minX + 1, "the branch control is not before Pull")

        let appearance = dark ? "dark" : "light"
        app.keepScreenshot("0633-toolbar-\(appearance)", in: self)
        // #0662: the strip under Pull is under the "App Background Activity"
        // banner (#0432); dismiss it so the strip samples the toolbar.
        app.dismissBackgroundActivityBanner()
        assertAppearance(app, of: pull, dark: dark)
        guard !dark else { return }

        // The branch menu switches branch, and the toolbar's Undo puts it back.
        branch.click()
        let side = app.menuItems[UITestRemoteFixture.toolbarSide]
        XCTAssertTrue(side.waitForExistence(timeout: 10), "the branch menu does not list toolbar-side")
        app.keepScreenshot("0633-branch-menu-light", in: self)
        side.click()
        XCTAssertTrue(repo.wait { repo.headBranch() == UITestRemoteFixture.toolbarSide },
                      "choosing toolbar-side did not switch HEAD (on “\(repo.headBranch())”)")
        XCTAssertTrue(waitForText(branch, UITestRemoteFixture.toolbarSide),
                      "the branch control still reads “\(branch.label)”")
        XCTAssertTrue(app.text(containing: "no upstream").waitForExistence(timeout: 30),
                      "toolbar-side has no upstream, and the toolbar does not say so")
        XCTAssertTrue(waitForLabel(pull, "Pull"), "Pull reads “\(pull.label)” on a branch with no upstream")

        let undo = app.buttons.matching(identifier: "toolbar-undo").firstMatch
        XCTAssertTrue(waitForEnabled(undo), "the toolbar's Undo is not enabled after the switch")
        XCTAssertTrue(
            app.clickPastBanner(undo, until: app.text(containing: "↑1 ↓1 diverged from origin"),
                                timeout: 30, name: "undo-switch", test: self),
            "after Undo the toolbar does not say remote-main is 1 ahead, 1 behind origin")
        XCTAssertTrue(repo.wait { repo.headBranch() == UITestRemoteFixture.branch },
                      "Undo did not switch back to remote-main (on “\(repo.headBranch())”)")
        XCTAssertTrue(waitForText(branch, UITestRemoteFixture.branch),
                      "after Undo the branch control reads “\(branch.label)”")
    }

    /// Waits until `element`'s label or title contains `text`.
    @MainActor
    func waitForText(_ element: XCUIElement, _ text: String) -> Bool {
        let matches = NSPredicate(format: "label CONTAINS %@ OR title CONTAINS %@", text, text)
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: matches, object: element)],
                                timeout: 30) == .completed
    }

    @MainActor
    func waitForEnabled(_ element: XCUIElement) -> Bool {
        let enabled = NSPredicate(format: "isEnabled == true")
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: enabled, object: element)],
                                timeout: 30) == .completed
    }
}

final class Spike0633ToolbarLightUITests: Spike0633ToolbarSupport {
    @MainActor
    func testToolbarBranchControlCountsAndSwitchInLight() { checkToolbar(dark: false) }
}

final class Spike0633ToolbarDarkUITests: Spike0633ToolbarSupport {
    @MainActor
    func testToolbarBranchControlAndCountsInDark() { checkToolbar(dark: true) }
}
