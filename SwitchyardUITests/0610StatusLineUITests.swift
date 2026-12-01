// 0610StatusLineUITests.swift
//
// #0610 (umbrella #0605, guide §11 decision 50): one status line under the
// map replaces the header strip. It reads the branch, names the last
// journal operation after Fixup with Parent (#0614: "Fixed up “stack tip”
// into “stack split”"), and after Edit ▸ Undo Fixup restores git's state
// reads "Undid Fixup"; the strip's "Stash: N" /
// "Staged: N" counts are gone from the window. Run once in Light and once
// in Dark (a second launch in one session opens no window, so each
// appearance is its own class and VM run); Dark is the app's
// `-uiTestDarkAppearance` launch flag (SwitchyardApp.init, #0606).

import AppKit
import XCTest

class Spike0610StatusLineSupport: XCTestCase {
    @MainActor
    func checkStatusLine(dark: Bool) {
        let repo = GitRepo(path: HistoryFixture.path("fixup"))
        let before = GitStateSnapshot(repo)
        let tip = repo.oid("stack")
        let grandparent = repo.oid("stack~2")
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", HistoryFixture.path("fixup"), "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 60), "the app opened no window")

        let line = app.descendants(matching: .any).matching(identifier: "status-line").firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 30), "the window has no status line")
        XCTAssertTrue(app.header(beginningWith: "On branch stack").waitForExistence(timeout: 30),
                      "the status line does not read On branch stack")
        // The header strip is gone: its counts are nowhere in the window.
        let strip = NSPredicate(format: "label BEGINSWITH 'Stash: ' OR value BEGINSWITH 'Stash: '"
            + " OR label BEGINSWITH 'Staged: ' OR value BEGINSWITH 'Staged: '")
        XCTAssertEqual(app.staticTexts.matching(strip).count, 0, "the header strip's counts are still shown")
        // The tracking text sits below the map, in the window's lower half.
        let tracking = app.header(beginningWith: "On branch stack")
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(tracking.frame.midY, window.midY,
                             "the branch line is not under the map (y \(tracking.frame.midY) in \(window))")
        // A fresh fixture's journal is empty: no last operation.
        let message = app.staticTexts.matching(identifier: "status-line-message").firstMatch
        XCTAssertFalse(message.exists, "the status line names an operation before any ran")

        app.selectHistoryRow(subject: HistoryFixture.stackTip)
        app.chooseCommitMenuItem("Fixup with Parent")
        // Fixup moves `stack` twice (#0595), so wait for the folded result.
        XCTAssertTrue(
            repo.wait { repo.oid("stack") != tip && repo.headBranch() == "stack"
                && repo.parents(of: "stack") == [grandparent] },
            "the fold never landed:\n\(repo.graph("stack"))")

        let fixedUp = "Fixed up “\(HistoryFixture.stackTip)” into “\(HistoryFixture.stackSplit)”"
        XCTAssertTrue(waitForText(message, fixedUp),
                      "the status line reads “\(message.label)” / “\(String(describing: message.value))”, not “\(fixedUp)”")
        let appearance = dark ? "dark" : "light"
        app.keepScreenshot("0610-status-line-\(appearance)", in: self)
        assertAppearance(app, of: line, dark: dark)

        app.menuBars.menuBarItems["Edit"].click()
        let undo = app.menuBars.menuItems["Undo Fixup"]
        XCTAssertTrue(undo.waitForExistence(timeout: 10), "the Edit menu offers no Undo Fixup")
        undo.click()
        repo.assertRestored(to: before, "Edit ▸ Undo Fixup did not restore stack")
        // #0614: the line says what the Undo did.
        XCTAssertTrue(waitForText(message, "Undid Fixup"),
                      "the status line reads “\(message.label)” after Undo, not “Undid Fixup”")
        app.keepScreenshot("0610-status-line-after-undo-\(appearance)", in: self)
    }

    /// Waits until `element`'s label or value is `text` — the message
    /// follows the journal listing, which reloads after the operation.
    @MainActor
    func waitForText(_ element: XCUIElement, _ text: String) -> Bool {
        let matches = NSPredicate(format: "label == %@ OR value == %@", text, text)
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: matches, object: element)],
                                timeout: 30) == .completed
    }

    /// The status line's own background follows the appearance: a strip in
    /// its leading padding, clear of the text.
    @MainActor
    func assertAppearance(_ app: XCUIApplication, of line: XCUIElement, dark: Bool) {
        let window = app.windows.firstMatch
        let shot = window.screenshot()
        let strip = CGRect(x: line.frame.minX + 2, y: line.frame.minY + 2,
                           width: 6, height: max(line.frame.height - 4, 1))
        let luminance = meanLuminance(of: shot, window: window.frame, rect: strip)
        if dark {
            XCTAssertLessThan(luminance, 0.45, "the status line is light in Dark mode (luminance \(luminance))")
        } else {
            XCTAssertGreaterThan(luminance, 0.55, "the status line is dark in Light mode (luminance \(luminance))")
        }
    }

    /// Mean Rec. 709 luminance (0 black … 1 white) of `rect`, in screen
    /// points, inside a screenshot of the window whose frame is `window`.
    @MainActor
    func meanLuminance(of shot: XCUIScreenshot, window: CGRect, rect: CGRect) -> Double {
        guard let image = shot.image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return -1 }
        let scale = CGFloat(image.width) / window.width
        let pixels = CGRect(x: (rect.minX - window.minX) * scale, y: (rect.minY - window.minY) * scale,
                            width: rect.width * scale, height: rect.height * scale).integral
        guard let crop = image.cropping(to: pixels) else { return -1 }
        let bitmap = NSBitmapImageRep(cgImage: crop)
        guard bitmap.pixelsWide > 0, bitmap.pixelsHigh > 0 else { return -1 }
        var total = 0.0
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB)
                total += 0.2126 * Double(color?.redComponent ?? 0) + 0.7152 * Double(color?.greenComponent ?? 0)
                    + 0.0722 * Double(color?.blueComponent ?? 0)
            }
        }
        return total / Double(bitmap.pixelsWide * bitmap.pixelsHigh)
    }
}

final class Spike0610StatusLineLightUITests: Spike0610StatusLineSupport {
    @MainActor
    func testStatusLineNamesTheLastOperationInLight() { checkStatusLine(dark: false) }
}

final class Spike0610StatusLineDarkUITests: Spike0610StatusLineSupport {
    @MainActor
    func testStatusLineNamesTheLastOperationInDark() { checkStatusLine(dark: true) }
}
