// 0618ContentModeUITests.swift
//
// #0618 (umbrella #0617, guide §11 decision 50): the sidebar's Map (⌘1) and
// Commit (⌘2) rows switch the content area; the Commit row carries the
// changed-file count as a badge; the map keeps its selection and scroll
// position across a switch. Light and Dark are separate classes (a second
// launch in one session opens no window); Dark is `-uiTestDarkAppearance`
// (#0606). Each spike runs in its own VM clone with a fresh map fixture, so
// the untracked file written below cannot reach another spike.

import XCTest

class Spike0618ContentModeSupport: XCTestCase {
    @MainActor
    func checkContentModes(dark: Bool) throws {
        // One untracked file, so the Commit row has a badge: the map fixture
        // is otherwise clean.
        let file = URL(fileURLWithPath: UITestMapFixture.repositoryPath)
            .appendingPathComponent("0618-badge.txt")
        try "an untracked file\n".write(to: file, atomically: true, encoding: .utf8)
        addTeardownBlock { try? FileManager.default.removeItem(at: file) }

        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UITestMapFixture.repositoryPath, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 60), "the app opened no window")
        let appearance = dark ? "dark" : "light"
        let window = app.windows.firstMatch

        let mapRow = window.buttons["sidebar-map"]
        let commitRow = window.buttons["sidebar-commit"]
        XCTAssertTrue(mapRow.waitForExistence(timeout: 30), "the sidebar has no Map row")
        XCTAssertTrue(commitRow.exists, "the sidebar has no Commit row")
        XCTAssertTrue(mapRow.isSelected, "the window did not open on the map")

        let badge = window.staticTexts["sidebar-commit-badge"]
        XCTAssertTrue(badge.waitForExistence(timeout: 30), "the Commit row has no badge")
        XCTAssertEqual(text(badge), "1", "the badge does not count the one untracked file")

        // Select a commit on the map and note where its bubble sits.
        let bubble = app.staticTexts["map-bubble-subject"]
        app.selectHistoryRow(subject: UITestMapFixture.mainTip)
        XCTAssertTrue(bubble.waitForExistence(timeout: 10), "selecting main's tip showed no bubble")
        let bubbleFrame = bubble.frame
        app.keepScreenshot("0618-map-\(appearance)", in: self)

        // ⌘2 shows the Commit view and hides the map.
        let message = window.textViews["commit-message"]
        app.typeKey("2", modifierFlags: .command)
        XCTAssertTrue(message.waitForExistence(timeout: 10), "⌘2 did not show the Commit view")
        XCTAssertTrue(commitRow.isSelected, "⌘2 did not select the Commit row")
        XCTAssertFalse(mapRow.isSelected, "the Map row is still selected in Commit")
        XCTAssertTrue(waitForGone(bubble), "the map still shows beside the Commit view")
        XCTAssertTrue(app.changesRow("0618-badge.txt", staged: false).waitForExistence(timeout: 10),
                      "the Commit view does not list the untracked file")
        app.keepScreenshot("0618-commit-\(appearance)", in: self)

        // ⌘1 returns to the map: same selection, same scroll position.
        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(bubble.waitForExistence(timeout: 10), "⌘1 did not show the map")
        XCTAssertTrue(waitForGone(message), "the Commit view still shows on the map")
        XCTAssertTrue(mapRow.isSelected, "⌘1 did not select the Map row")
        XCTAssertEqual(text(bubble), UITestMapFixture.mainTip, "the map lost its selection")
        XCTAssertEqual(bubble.frame, bubbleFrame, "the map lost its scroll position")

        // The sidebar rows switch too.
        commitRow.click()
        XCTAssertTrue(message.waitForExistence(timeout: 10), "the Commit row did not show the Commit view")
        mapRow.click()
        XCTAssertTrue(bubble.waitForExistence(timeout: 10), "the Map row did not show the map")
        XCTAssertEqual(text(bubble), UITestMapFixture.mainTip, "the Map row lost the selection")
        XCTAssertEqual(bubble.frame, bubbleFrame, "the Map row lost the scroll position")
    }

    @MainActor
    func waitForGone(_ element: XCUIElement) -> Bool {
        let gone = NSPredicate { _, _ in !element.exists }
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: gone, object: nil)],
                                timeout: 10) == .completed
    }

    /// A static text's string: macOS puts it in `value` or `label`.
    @MainActor
    func text(_ element: XCUIElement) -> String {
        guard element.exists else { return "" }
        if let value = element.value as? String, !value.isEmpty { return value }
        return element.label
    }
}

final class Spike0618ContentModeLightUITests: Spike0618ContentModeSupport {
    @MainActor
    func testMapAndCommitSwitchInLight() throws { try checkContentModes(dark: false) }
}

final class Spike0618ContentModeDarkUITests: Spike0618ContentModeSupport {
    @MainActor
    func testMapAndCommitSwitchInDark() throws { try checkContentModes(dark: true) }
}
