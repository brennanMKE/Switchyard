// 0641BubbleDateUITests.swift
//
// #0641 (umbrella #0605, guide §11 decision 50): the map bubble's id/author
// line ends with the commit's author date, relative ("5 min. ago"), read from
// the `%at` `CommitLog` now carries. Light and Dark each get their own class
// and launch (a second launch in one session opens no window); Dark is the
// app's `-uiTestDarkAppearance` flag (#0606).

import XCTest

class Spike0641BubbleDateSupport: XCTestCase {
    @MainActor
    func checkDate(dark: Bool) {
        let repo = GitRepo(path: UITestFixture.repositoryPath)
        let authorTime = TimeInterval(repo.git("log", "-1", "--format=%at", UITestFixture.branch)) ?? -1
        XCTAssertGreaterThan(authorTime, 0, "could not read the tip's author time")

        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UITestFixture.repositoryPath, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 60), "the app opened no window")
        XCTAssertTrue(app.historyRows(containing: UITestFixture.tipSubject).firstMatch.waitForExistence(timeout: 30),
                      "the map did not load")

        app.selectHistoryRow(subject: UITestFixture.tipSubject)
        let date = app.staticTexts["map-bubble-date"]
        XCTAssertTrue(date.waitForExistence(timeout: 10), "the bubble shows no date")
        let shown = text(date)

        // The app formatted it a moment ago; accept what the same formatter
        // prints for any "now" in the last two minutes, so a minute ticking
        // over between the two cannot fail the run.
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        let commitDate = Date(timeIntervalSince1970: authorTime)
        let now = Date()
        let candidates = Set((0...120).map {
            formatter.localizedString(for: commitDate, relativeTo: now.addingTimeInterval(-TimeInterval($0)))
        })
        XCTAssertTrue(candidates.contains(shown),
                      "the bubble's date reads \"\(shown)\", expected one of \(candidates.sorted())")

        // The date shares the id/author line: same row, right of the author.
        let author = app.staticTexts["map-bubble-author"]
        XCTAssertEqual(date.frame.midY, author.frame.midY, accuracy: 4, "the date is not on the id/author line")
        XCTAssertGreaterThanOrEqual(date.frame.minX, author.frame.maxX, "the date is not right of the author")

        let attachment = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        attachment.name = dark ? "0641-bubble-date-dark" : "0641-bubble-date-light"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// A static text's string: macOS puts it in `value` or `label`.
    @MainActor
    func text(_ element: XCUIElement) -> String {
        guard element.exists else { return "" }
        if let value = element.value as? String, !value.isEmpty { return value }
        return element.label
    }
}

final class Spike0641BubbleDateLightUITests: Spike0641BubbleDateSupport {
    @MainActor
    func testTheBubbleDateInLight() { checkDate(dark: false) }
}

final class Spike0641BubbleDateDarkUITests: Spike0641BubbleDateSupport {
    @MainActor
    func testTheBubbleDateInDark() { checkDate(dark: true) }
}
