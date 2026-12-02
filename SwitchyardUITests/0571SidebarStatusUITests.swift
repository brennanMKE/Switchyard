// 0571SidebarStatusUITests.swift
//
// #0571: the sidebar's branch status follows a commit — the switch
// fixture's switch-main shows no badge (in sync) until a commit makes it
// ↑1. #0634: the row shows compact badges; the sentence is its hover text.

import XCTest

final class Spike0571SidebarStatusUITests: XCTestCase {
    @MainActor
    func testTheBranchRowCountsACommit() {
        let app = XCUIApplication()
        app.launchWithSwitchFixture()
        XCTAssertTrue(app.sidebarRow(named: UITestSwitchFixture.main).waitForExistence(timeout: 30),
                      "the sidebar does not list switch-main")
        let sidebar = app.outlines["Sidebar"]
        XCTAssertFalse(sidebar.staticTexts.matching(NSPredicate(
            format: "label CONTAINS %@ OR value CONTAINS %@", "in sync", "in sync")).firstMatch.exists,
                       "the row still shows a sentence")
        XCTAssertFalse(app.sidebarRow(named: "↑1").exists, "switch-main starts ahead of origin")
        let stage = app.buttons["stage-file-notes.txt"]
        XCTAssertTrue(stage.waitForExistence(timeout: 30), "notes.txt has no Stage button")
        stage.click()
        XCTAssertTrue(app.changesRow("notes.txt", staged: true).waitForExistence(timeout: 30),
                      "notes.txt was not staged")
        let editor = app.textViews["commit-message"]
        editor.click()
        editor.typeText("0571 commit")
        app.buttons["commit-button"].click()
        XCTAssertTrue(app.header(beginningWith: "On branch switch-main · 1 ahead").waitForExistence(timeout: 30),
                      "the commit did not land")
        XCTAssertTrue(app.sidebarRow(named: "↑1").waitForExistence(timeout: 30),
                      "the sidebar row still does not count the commit")
        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        shot.name = "0571-sidebar-ahead"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
