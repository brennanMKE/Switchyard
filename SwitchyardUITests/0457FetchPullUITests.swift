import XCTest

/// #0457: Fetch shows the new remote commit as "1 behind" in the header,
/// Pull fast-forwards the branch onto it, and Edit ▸ Undo Pull takes the
/// pull back to "1 behind" — the fetch stays, it is its own entry. The remote is a bare repository inside the guest (#0455).
final class Spike0457FetchPullUITests: XCTestCase {
    @MainActor
    func testFetchThenPullThenUndoPull() {
        let app = XCUIApplication()
        app.launchWithRemoteFixture(UITestRemoteFixture.pullRepository)
        let upToDate = "up to date with \(UITestRemoteFixture.upstream)"
        XCTAssertTrue(app.text(containing: upToDate).waitFast(timeout: 30),
                      "the header does not start up to date")

        let fetch = app.remoteButton("fetch")
        XCTAssertTrue(fetch.waitFast(timeout: 10), "no Fetch button in the toolbar")
        XCTAssertTrue(fetch.isEnabled, "Fetch is disabled with a remote configured")
        // #0655: Fetch, Pull and Push sit under the "App Background Activity"
        // banner (#0432). In the M10 run the Pull click at {875, 41} landed on
        // the banner: no pull ran (status line "Last: Fetch", Edit ▸ "Undo
        // Fetch"), so both later assertions failed. Each click dismisses the
        // banner first and is retried once if it changed nothing.
        XCTAssertTrue(
            app.clickPastBanner(
                fetch, until: app.text(containing: "1 behind \(UITestRemoteFixture.upstream)"),
                timeout: 60, name: "fetch", test: self),
            "after Fetch the header does not say 1 behind")

        let pull = app.remoteButton("pull")
        XCTAssertTrue(pull.isEnabled, "Pull is disabled on a branch with an upstream")
        XCTAssertTrue(
            app.clickPastBanner(pull, until: app.text(containing: upToDate), timeout: 30,
                                name: "pull", test: self),
            "after Pull the header is not up to date")
        let pulled = app.historyRows(containing: UITestRemoteFixture.remoteSubject).firstMatch
        XCTAssertTrue(pulled.waitFast(timeout: 60), "Pull did not bring the remote commit into History")

        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        shot.name = "remote-pulled"
        shot.lifetime = .keepAlways
        add(shot)

        // Select a commit so no text view is first responder (#0448).
        app.selectHistoryRow(subject: UITestRemoteFixture.remoteSubject)
        app.menuBars.menuBarItems["Edit"].click()
        let undo = app.menuBars.menuItems["Undo Pull"]
        XCTAssertTrue(undo.waitFast(timeout: 10), "the Edit menu offers no Undo Pull")
        undo.click()
        // Undo Pull restores the state before the pull, and that state
        // already had the fetch: the branch is 1 behind again, and the
        // remote commit stays in History as origin's.
        XCTAssertTrue(
            app.text(containing: "1 behind \(UITestRemoteFixture.upstream)").waitFast(timeout: 30),
            "after Undo Pull the header does not say 1 behind")
    }
}

/// #0457: a Pull that cannot fast-forward shows an alert with git's own
/// line and our advice, and changes nothing.
final class Spike0457PullRefusedUITests: XCTestCase {
    @MainActor
    func testDivergedPullShowsAnAlert() {
        let app = XCUIApplication()
        app.launchWithRemoteFixture(UITestRemoteFixture.divergedRepository)
        // #0696: the toolbar's Pull exists, disabled, while the window still
        // shows "Loading…"; a click then does nothing. Wait for the loaded
        // header first, as Spike0457FetchPullUITests does.
        XCTAssertTrue(
            app.text(containing: "1 ahead of \(UITestRemoteFixture.upstream)").waitFast(timeout: 30),
            "the header does not start 1 ahead")
        let pull = app.remoteButton("pull")
        XCTAssertTrue(pull.waitFast(timeout: 30), "no Pull button in the toolbar")
        XCTAssertTrue(pull.isEnabled, "Pull is disabled on a branch with an upstream")
        app.dismissBackgroundActivityBanner()
        pull.click()

        let title = app.text(containing: "Couldn’t Pull")
        XCTAssertTrue(title.waitFast(timeout: 60), "no Couldn’t Pull alert")
        XCTAssertTrue(app.text(containing: "Not possible to fast-forward").exists,
                      "the alert does not show git's fatal line")
        XCTAssertTrue(app.text(containing: "have diverged").exists, "the alert does not explain")

        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "remote-pull-refused"
        shot.lifetime = .keepAlways
        add(shot)
        // Return presses the alert's default OK (a `buttons["OK"]` query
        // also matches the Touch Bar's copy, which cannot be clicked).
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(app.text(containing: "1 ahead, 1 behind").waitFast(timeout: 30),
                      "after the refused Pull the header does not show the divergence it fetched")
    }
}
