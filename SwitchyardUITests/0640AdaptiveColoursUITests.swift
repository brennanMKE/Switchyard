// 0640AdaptiveColoursUITests.swift
//
// #0640 (umbrella #0637, guide §11 decision 50): the three non-adaptive
// colours YardUI spelled were all on the map -- the merge node's hollow
// centre (cleared with `.color(.black)`, now `.foreground`) and the commit
// bubble's shadow (`.black.opacity(0.18)`, now the system shadow colour).
// Select the fixture's --no-ff merge so both are on screen, check the bubble
// shows it, and capture the window. Run once in Light and once in Dark: a
// second launch in one session opens no window, so each appearance is its
// own class and VM run; Dark is the app's `-uiTestDarkAppearance` (#0606).

import XCTest

class Spike0640AdaptiveColoursSupport: XCTestCase {
    /// The map fixture's --no-ff merge (make-map-fixture.sh, "map main 09").
    static let mergeSubject = "map main 09 merge gone topic"

    @MainActor
    func checkMergeAndBubble(dark: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UITestMapFixture.repositoryPath, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 60), "the app opened no window")
        XCTAssertTrue(app.historyRows(containing: UITestMapFixture.mainTip).firstMatch.waitForExistence(timeout: 30),
                      "the map did not load")

        app.selectHistoryRow(subject: Self.mergeSubject)
        let subject = app.staticTexts["map-bubble-subject"]
        XCTAssertTrue(subject.waitForExistence(timeout: 10), "selecting the merge showed no bubble")
        XCTAssertEqual(text(subject), Self.mergeSubject, "the bubble is not the merge's")
        let bubble = app.groups["map-bubble"].exists ? app.groups["map-bubble"] : app.otherElements["map-bubble"]
        XCTAssertTrue(bubble.exists, "the bubble has no “map-bubble” element")

        app.keepScreenshot("0640-map-merge-\(dark ? "dark" : "light")", in: self)
    }

    /// A static text's string: macOS puts it in `value` or `label`.
    @MainActor
    func text(_ element: XCUIElement) -> String {
        guard element.exists else { return "" }
        if let value = element.value as? String, !value.isEmpty { return value }
        return element.label
    }
}

final class Spike0640AdaptiveColoursLightUITests: Spike0640AdaptiveColoursSupport {
    @MainActor
    func testTheMergeNodeAndBubbleInLight() { checkMergeAndBubble(dark: false) }
}

final class Spike0640AdaptiveColoursDarkUITests: Spike0640AdaptiveColoursSupport {
    @MainActor
    func testTheMergeNodeAndBubbleInDark() { checkMergeAndBubble(dark: true) }
}
