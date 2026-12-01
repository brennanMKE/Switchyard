// 0644CommitDetailDateUITests.swift
//
// #0644 (umbrella #0632, guide §11 decision 50): the Detail pane shows the
// selected commit's author date, absolute ("Nov 14, 2023 at 10:13 PM"), on
// its own line under the id/author line, read from the `%at` `CommitLog`
// carries since #0641. Light and Dark each get their own class and launch (a
// second launch in one session opens no window); Dark is the app's
// `-uiTestDarkAppearance` flag (#0606).

import XCTest

class Spike0644CommitDetailDateSupport: XCTestCase {
    @MainActor
    func checkDate(dark: Bool) {
        let repo = GitRepo(path: UITestFixture.repositoryPath)
        let authorTime = TimeInterval(repo.git("log", "-1", "--format=%at", UITestFixture.branch)) ?? -1
        XCTAssertGreaterThan(authorTime, 0, "could not read the tip's author time")
        // The app and the runner share the VM's locale and time zone, so the
        // same style formats the same string.
        let expected = Date(timeIntervalSince1970: authorTime)
            .formatted(Date.FormatStyle(date: .abbreviated, time: .shortened))

        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UITestFixture.repositoryPath, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 60), "the app opened no window")
        XCTAssertTrue(app.historyRows(containing: UITestFixture.tipSubject).firstMatch.waitForExistence(timeout: 30),
                      "the History did not load")

        app.selectHistoryRow(subject: UITestFixture.tipSubject)
        let date = app.staticTexts["commit-detail-date"]
        XCTAssertTrue(date.waitForExistence(timeout: 30), "the Detail pane shows no date")
        XCTAssertEqual(text(date), expected, "the Detail pane's date")

        // The date has its own line directly under the id/author line, and
        // the author still fits on one line (a single caption line is under
        // 20 pt tall; the first plan wrapped it to two).
        let author = app.staticTexts["commit-detail-author"]
        XCTAssertTrue(author.exists, "the Detail pane shows no author")
        XCTAssertGreaterThanOrEqual(date.frame.minY, author.frame.maxY - 1, "the date is not below the id/author line")
        XCTAssertLessThan(date.frame.minY - author.frame.maxY, 20, "the date is not directly under the id/author line")
        XCTAssertLessThan(author.frame.height, 20, "the author wraps (height \(author.frame.height))")

        let attachment = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        attachment.name = dark ? "0644-detail-date-dark" : "0644-detail-date-light"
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

final class Spike0644CommitDetailDateLightUITests: Spike0644CommitDetailDateSupport {
    @MainActor
    func testTheDetailDateInLight() { checkDate(dark: false) }
}

final class Spike0644CommitDetailDateDarkUITests: Spike0644CommitDetailDateSupport {
    @MainActor
    func testTheDetailDateInDark() { checkDate(dark: true) }
}
