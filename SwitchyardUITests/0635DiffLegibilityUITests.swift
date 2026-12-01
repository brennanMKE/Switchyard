// 0635DiffLegibilityUITests.swift
//
// #0635 (umbrella #0632, guide §11 decision 50): diff lines are 12 pt
// monospaced with old and new line numbers, and Diff Options ▸ Wrap Lines
// (on by default) keeps a long line on one row when turned off, and is
// stored in the app's defaults. Run once in Light and once in Dark, each
// its own class and its own launch (#0606's note on why).

import AppKit
import XCTest

class Spike0635DiffLegibilitySupport: Spike0606CommitBubbleSupport {
    @MainActor
    func checkDiff(dark: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UITestDiffOptionsFixture.repositoryPath, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 60), "the app opened no window")
        let appearance = dark ? "dark" : "light"

        // Line numbers: code.txt's old line 15 became new line 17.
        let code = app.changesRow(UITestDiffOptionsFixture.code, staged: false)
        XCTAssertTrue(code.waitForExistence(timeout: 30), "code.txt is not listed")
        code.click()
        let added = app.staticTexts["+total = compute(10);"]
        XCTAssertTrue(added.waitForExistence(timeout: 30), "the diff does not show the edit")
        let gutters = app.staticTexts.matching(identifier: "diff-line-numbers")
        // TEMP-0635-DIAG
        for line in app.debugDescription.split(separator: "\n") where line.contains("line 09") || line.contains("diff-line") || line.contains("old line") {
            print("DIAG0635 \(line)")
        }
        XCTAssertTrue(gutters.matching(NSPredicate(format: "label == %@", "old line 15")).firstMatch.exists,
                      "no gutter reads old line 15 for -total = compute(1);")
        XCTAssertTrue(gutters.matching(NSPredicate(format: "label == %@", "new line 17")).firstMatch.exists,
                      "no gutter reads new line 17 for +total = compute(10);")
        XCTAssertTrue(gutters.matching(NSPredicate(format: "label == %@", "old line 9, new line 9")).firstMatch
                        .exists, "no gutter reads old line 9, new line 9 for the first context line")
        // 12 pt monospaced: one row is taller than the 10 pt caption's 13 pt.
        XCTAssertGreaterThanOrEqual(added.frame.height, 14, "the diff line is not 12 pt (\(added.frame.height))")
        shot(window, "0635-numbers-\(appearance)")

        // Wrap Lines, on by default: the wide line takes several rows.
        app.changesRow(UITestDiffOptionsFixture.wide, staged: false).click()
        // An identifier query is capped at 128 characters; the line is longer.
        let wideText = "+" + UITestDiffOptionsFixture.wideLine
        let wide = app.staticTexts.matching(NSPredicate(format: "label == %@ OR value == %@", wideText, wideText))
            .firstMatch
        let short = app.staticTexts[" short line"]
        XCTAssertTrue(wide.waitForExistence(timeout: 30), "wide.txt's diff does not show the wide line")
        XCTAssertTrue(short.exists, "wide.txt's diff does not show its context line")
        XCTAssertGreaterThan(wide.frame.height, short.frame.height * 1.5,
                             "the wide line is not wrapped by default (\(wide.frame.height) vs \(short.frame.height))")
        XCTAssertLessThanOrEqual(wide.frame.maxX, window.frame.maxX + 1, "a wrapped line runs past the window")
        shot(window, "0635-wrapped-\(appearance)")

        // Light or Dark: the row beside the context line is the window's background.
        let strip = CGRect(x: short.frame.maxX + 20, y: short.frame.midY - 2, width: 40, height: 4)
        let luminance = meanLuminance(of: window.screenshot(), window: window.frame, rect: strip)
        if dark {
            XCTAssertLessThan(luminance, 0.45, "the diff is light in Dark mode (luminance \(luminance))")
        } else {
            XCTAssertGreaterThan(luminance, 0.55, "the diff is dark in Light mode (luminance \(luminance))")
        }

        // Wrap Lines off: one row, wider than the window, scrolled sideways.
        let menu = window.descendants(matching: .any).matching(identifier: "diff-options").firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10), "no Diff Options menu")
        menu.click()
        let entry = app.menuItems["Wrap Lines"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "Diff Options has no Wrap Lines")
        entry.click()
        let oneRow = NSPredicate { _, _ in abs(wide.frame.height - short.frame.height) < 2 }
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: oneRow, object: nil)],
                                        timeout: 10), .completed,
                       "Wrap Lines off left the wide line \(wide.frame.height) pt tall")
        XCTAssertGreaterThan(wide.frame.width, window.frame.width, "the unwrapped line is not wider than the window")
        shot(window, "0635-unwrapped-\(appearance)")

        // Stored like Highlight Changed Words: in the app's defaults.
        XCTAssertEqual(defaultsValue("diffWrapsLines"), "0", "Wrap Lines off is not stored in the app's defaults")
    }

    /// `defaults read co.sstools.Switchyard <key>`, trimmed.
    func defaultsValue(_ key: String) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        process.arguments = ["read", "co.sstools.Switchyard", key]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        guard (try? process.run()) != nil else { return "could not run defaults" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @MainActor
    private func shot(_ window: XCUIElement, _ name: String) {
        let attachment = XCTAttachment(screenshot: window.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

final class Spike0635DiffLegibilityLightUITests: Spike0635DiffLegibilitySupport {
    @MainActor
    func testTheDiffInLight() { checkDiff(dark: false) }
}

final class Spike0635DiffLegibilityDarkUITests: Spike0635DiffLegibilitySupport {
    @MainActor
    func testTheDiffInDark() { checkDiff(dark: true) }
}
