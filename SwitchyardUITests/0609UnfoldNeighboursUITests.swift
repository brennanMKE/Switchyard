// 0609UnfoldNeighboursUITests.swift
//
// #0609 (umbrella #0605): the selected commit's first parent never sits in
// a fold. On the map fixture "map main 06".."04" fold into "⋯ 3" under
// "map main 07" (a fork point, so always drawn). Selecting "map main 07"
// keeps its first parent "map main 06" out of the fold, which leaves a run
// of two -- shorter than a fold -- so "map main 05" shows too.

import XCTest

final class Spike0609UnfoldNeighboursUITests: XCTestCase {
    @MainActor
    func testSelectingACommitUnfoldsItsParent() {
        let app = XCUIApplication()
        app.launchWithMapFixture()
        let main = app.historyRows(containing: UITestMapFixture.mainTip).firstMatch
        XCTAssertTrue(main.waitForExistence(timeout: 30), "the map did not load")
        let parent = app.historyRows(containing: "map main 06").firstMatch
        XCTAssertFalse(parent.exists, "“map main 06” is drawn before its child is selected")
        XCTAssertFalse(app.historyRows(containing: UITestMapFixture.foldedMain).firstMatch.exists,
                       "\(UITestMapFixture.foldedMain) is drawn before its run is broken")

        app.selectHistoryRow(subject: "map main 07")
        XCTAssertTrue(parent.waitForExistence(timeout: 10),
                      "selecting “map main 07” left its first parent in a fold")
        XCTAssertTrue(app.historyRows(containing: UITestMapFixture.foldedMain).firstMatch.exists,
                      "the two commits left under the parent still fold")
        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        shot.name = "0609-parent-unfolded"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
