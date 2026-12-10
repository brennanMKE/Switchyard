// 0699ComposerButtonsUITests.swift
//
// #0699: at the default 1024-pt window the map's Detail pane is 280 pt wide,
// and the composer's "Fix Up into Earlier Commits…" and "Stash Changes…"
// wrapped one or two letters per line. Open the changes fixture (a staged
// and unstaged change, so the composer is up), check each button is one
// line tall, and keep a screenshot. Light and Dark are separate classes: a
// second launch in one session opens no window (#0606).

import XCTest

class Spike0699ComposerButtonsSupport: XCTestCase {
    /// A small borderless button on one line is about 16 pt tall; a title
    /// wrapped per letter is over 100.
    static let oneLineHeight: CGFloat = 24

    @MainActor
    func checkButtons(dark: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UITestChangesFixture.repositoryPath, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitFast(timeout: 60), "the app opened no window")
        XCTAssertTrue(app.changesRow(UITestChangesFixture.staged, staged: true).waitFast(timeout: 30),
                      "the Detail pane does not list staged.txt")
        XCTAssertLessThanOrEqual(window.frame.width, 1024, "the window is wider than the default 1024 pt")

        let fixUp = app.buttons["absorb-staged"]
        let stash = app.buttons["stash-changes"]
        XCTAssertTrue(fixUp.waitFast(timeout: 10), "the composer has no Fix Up into Earlier Commits…")
        XCTAssertTrue(stash.exists, "the composer has no Stash Changes…")
        print("#0699 window \(window.frame) fix-up \(fixUp.frame) stash \(stash.frame)")
        XCTAssertLessThanOrEqual(fixUp.frame.height, Self.oneLineHeight,
                                 "Fix Up into Earlier Commits… wrapped: \(fixUp.frame)")
        XCTAssertLessThanOrEqual(stash.frame.height, Self.oneLineHeight,
                                 "Stash Changes… wrapped: \(stash.frame)")
        app.keepScreenshot("0699-composer-buttons-\(dark ? "dark" : "light")", in: self)
    }
}

final class Spike0699ComposerButtonsLightUITests: Spike0699ComposerButtonsSupport {
    @MainActor
    func testTheComposerButtonsAreOneLineInLight() { checkButtons(dark: false) }
}

final class Spike0699ComposerButtonsDarkUITests: Spike0699ComposerButtonsSupport {
    @MainActor
    func testTheComposerButtonsAreOneLineInDark() { checkButtons(dark: true) }
}
