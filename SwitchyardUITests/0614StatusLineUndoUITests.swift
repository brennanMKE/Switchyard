// 0614StatusLineUndoUITests.swift
//
// #0614 (umbrella #0612, guide §11 decision 50): after Fixup with Parent the
// status line says what happened — "Fixed up “stack tip” into “stack
// split”" — with an Undo link; the link undoes it (git state back to the
// pre-fixup snapshot) and the line reads "Undid Fixup" with "Redo ⇧⌘Z";
// that link redoes it (git state back to the post-fixup snapshot) and the
// line reads "Redid Fixup". Run once in Light and once in Dark (each its
// own class and VM run; Dark is `-uiTestDarkAppearance`, #0606).
//
// #0688 (from #0610): before any operation, the one status line under the
// map reads the branch, names no operation, and follows the appearance, and
// the old header strip's "Stash: N" / "Staged: N" counts are gone. The
// message texts are `StatusLine` (`StatusLineTests`); Edit ▸ Undo Fixup is
// `Spike0595FixupTipUITests`.

import AppKit
import XCTest

class Spike0614StatusLineUndoSupport: XCTestCase {
    @MainActor
    func checkUndoLink(dark: Bool) {
        let repo = GitRepo(path: HistoryFixture.path("fixup"))
        let before = GitStateSnapshot(repo)
        let tip = repo.oid("stack")
        let grandparent = repo.oid("stack~2")
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", HistoryFixture.path("fixup"), "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitFast(timeout: 60), "the app opened no window")
        let appearance = dark ? "dark" : "light"
        let message = app.staticTexts.matching(identifier: "status-line-message").firstMatch
        let link = app.descendants(matching: .any).matching(identifier: "status-line-link").firstMatch

        // #0610: the line itself, before any operation.
        let line = app.descendants(matching: .any).matching(identifier: "status-line").firstMatch
        XCTAssertTrue(line.waitFast(timeout: 30), "the window has no status line")
        let tracking = app.header(beginningWith: "On branch stack")
        XCTAssertTrue(tracking.waitFast(timeout: 30), "the status line does not read On branch stack")
        let strip = NSPredicate(format: "label BEGINSWITH 'Stash: ' OR value BEGINSWITH 'Stash: '"
            + " OR label BEGINSWITH 'Staged: ' OR value BEGINSWITH 'Staged: '")
        XCTAssertEqual(app.staticTexts.matching(strip).count, 0, "the header strip's counts are still shown")
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(tracking.frame.midY, window.midY,
                             "the branch line is not under the map (y \(tracking.frame.midY) in \(window))")
        XCTAssertFalse(message.exists, "the status line names an operation before any ran")
        assertAppearance(app, of: line, dark: dark)

        app.selectHistoryRow(subject: HistoryFixture.stackTip)
        app.chooseCommitMenuItem("Fixup with Parent")
        XCTAssertTrue(
            repo.wait { repo.oid("stack") != tip && repo.headBranch() == "stack"
                && repo.parents(of: "stack") == [grandparent] },
            "the fold never landed:\n\(repo.graph("stack"))")
        let after = GitStateSnapshot(repo)

        let fixedUp = "Fixed up “\(HistoryFixture.stackTip)” into “\(HistoryFixture.stackSplit)”"
        XCTAssertTrue(waitForText(message, fixedUp),
                      "the status line reads “\(message.label)” / “\(String(describing: message.value))”, not “\(fixedUp)”")
        XCTAssertTrue(waitForText(link, "Undo"), "the status line has no Undo link (“\(link.label)”)")
        app.keepScreenshot("0614-fixed-up-\(appearance)", in: self)

        link.click()
        repo.assertRestored(to: before, "the status line's Undo did not restore stack")
        XCTAssertTrue(waitForText(message, "Undid Fixup"),
                      "after Undo the status line reads “\(message.label)”, not “Undid Fixup”")
        XCTAssertTrue(waitForText(link, "Redo ⇧⌘Z"), "after Undo the link reads “\(link.label)”, not “Redo ⇧⌘Z”")
        app.keepScreenshot("0614-undid-\(appearance)", in: self)

        link.click()
        repo.assertRestored(to: after, "the status line's Redo did not put the fixup back")
        XCTAssertTrue(waitForText(message, "Redid Fixup"),
                      "after Redo the status line reads “\(message.label)”, not “Redid Fixup”")
        XCTAssertTrue(waitForText(link, "Undo"), "after Redo the link reads “\(link.label)”, not “Undo”")
    }

    /// Waits until `element`'s label, title or value is `text` — the line
    /// follows the journal listing, which reloads after each step.
    @MainActor
    func waitForText(_ element: XCUIElement, _ text: String) -> Bool {
        let matches = NSPredicate(format: "label == %@ OR title == %@ OR value == %@", text, text, text)
        return pollUntil(timeout: 30) { matches.evaluate(with: element) }
    }

    /// #0610: the status line's own background follows the appearance: a
    /// strip in its leading padding, clear of the text.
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

final class Spike0614StatusLineUndoLightUITests: Spike0614StatusLineUndoSupport {
    @MainActor
    func testStatusLineUndoAndRedoLinksInLight() { checkUndoLink(dark: false) }
}
