// 0613ToolbarUndoUITests.swift
//
// #0613 (umbrella #0612, guide §11 decision 50): the toolbar's Undo/Redo
// pair is named after the step each would take. Fixup with Parent from the
// Commit menu, then the toolbar reads "Undo Fixup"; clicking it restores
// git's state, and "Redo Fixup" puts the fold back. Run once in Light and
// once in Dark: a second launch in one session opens no window, so each
// appearance is its own class and its own VM run. Dark is the app's
// `-uiTestDarkAppearance` launch flag (SwitchyardApp.init, from #0606's
// plan): `defaults write -g AppleInterfaceStyle Dark` from the runner left
// the app Light (measured, this plan's first VM run: toolbar luminance
// 0.978 in the "Dark" run), and `-AppleInterfaceStyle Dark` as a launch
// argument opened no window (#0606's measurement).

import AppKit
import XCTest

class Spike0613ToolbarUndoSupport: XCTestCase {
    @MainActor
    func checkToolbarUndo(dark: Bool) {
        let repo = GitRepo(path: HistoryFixture.path("fixup"))
        let before = GitStateSnapshot(repo)
        let tip = repo.oid("stack")
        let grandparent = repo.oid("stack~2")
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", HistoryFixture.path("fixup"), "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 60), "the app opened no window")

        let undo = app.buttons.matching(identifier: "toolbar-undo").firstMatch
        let redo = app.buttons.matching(identifier: "toolbar-redo").firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 30), "the toolbar has no Undo button")
        XCTAssertTrue(redo.exists, "the toolbar has no Redo button")
        // A fresh fixture has an empty journal: both disabled, plain titles.
        XCTAssertFalse(undo.isEnabled, "Undo is enabled with nothing to undo")
        XCTAssertFalse(redo.isEnabled, "Redo is enabled with nothing to redo")

        app.selectHistoryRow(subject: HistoryFixture.stackTip)
        app.chooseCommitMenuItem("Fixup with Parent")
        // Fixup moves `stack` twice (#0595), so wait for the folded result.
        XCTAssertTrue(
            repo.wait { repo.oid("stack") != tip && repo.headBranch() == "stack"
                && repo.parents(of: "stack") == [grandparent] },
            "the fold never landed:\n\(repo.graph("stack"))")
        let folded = repo.oid("stack")

        XCTAssertTrue(waitForLabel(undo, "Undo Fixup"), "the toolbar Undo reads “\(undo.label)”, not “Undo Fixup”")
        XCTAssertTrue(undo.isEnabled, "Undo Fixup is disabled")
        let appearance = dark ? "dark" : "light"
        // #0662 (#0432's trap): since #0653 the toolbar's Undo sits under the
        // "App Background Activity" banner (x 664-1008). Dismiss it before
        // the screenshot and the luminance strip, which otherwise sample the
        // banner, and click Undo and Redo past it.
        app.dismissBackgroundActivityBanner()
        app.keepScreenshot("0613-undo-fixup-\(appearance)", in: self)
        assertAppearance(app, of: undo, dark: dark)

        XCTAssertTrue(
            app.clickPastBanner(undo, until: toolbarButton(app, "toolbar-redo", labelled: "Redo Fixup"),
                                timeout: 30, name: "undo-fixup", test: self),
            "the toolbar Redo reads “\(redo.label)” after Undo Fixup, not “Redo Fixup”")
        repo.assertRestored(to: before, "the toolbar's Undo Fixup did not restore stack")

        XCTAssertTrue(waitForLabel(redo, "Redo Fixup"), "the toolbar Redo reads “\(redo.label)”, not “Redo Fixup”")
        XCTAssertTrue(redo.isEnabled, "Redo Fixup is disabled")
        app.keepScreenshot("0613-redo-fixup-\(appearance)", in: self)
        XCTAssertTrue(
            app.clickPastBanner(redo, until: toolbarButton(app, "toolbar-undo", labelled: "Undo Fixup"),
                                timeout: 30, name: "redo-fixup", test: self),
            "the toolbar Undo reads “\(undo.label)” after Redo Fixup, not “Undo Fixup”")
        XCTAssertTrue(repo.wait { repo.oid("stack") == folded },
                      "the toolbar's Redo Fixup did not put the fold back:\n\(repo.graph("stack"))")
    }

    /// Waits until `element`'s label is `label` — the title follows the
    /// journal listing, which reloads after the operation.
    @MainActor
    func waitForLabel(_ element: XCUIElement, _ label: String) -> Bool {
        let matches = NSPredicate(format: "label == %@", label)
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: matches, object: element)],
                                timeout: 30) == .completed
    }

    /// #0662: the toolbar button `identifier` while it reads `label` — the
    /// `until:` of a `clickPastBanner` whose effect is a retitled button.
    @MainActor
    func toolbarButton(_ app: XCUIApplication, _ identifier: String, labelled label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@", identifier, label)).firstMatch
    }

    /// The window's toolbar strip beside the button follows the appearance.
    @MainActor
    func assertAppearance(_ app: XCUIApplication, of button: XCUIElement, dark: Bool) {
        let window = app.windows.firstMatch
        let shot = window.screenshot()
        // The strip just below the toolbar button: the title bar's own
        // background, not the button's glyphs.
        let strip = CGRect(x: button.frame.minX, y: button.frame.maxY + 2, width: button.frame.width, height: 3)
        let luminance = meanLuminance(of: shot, window: window.frame, rect: strip)
        if dark {
            XCTAssertLessThan(luminance, 0.45, "the toolbar is light in Dark mode (luminance \(luminance))")
        } else {
            XCTAssertGreaterThan(luminance, 0.55, "the toolbar is dark in Light mode (luminance \(luminance))")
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

final class Spike0613ToolbarUndoLightUITests: Spike0613ToolbarUndoSupport {
    @MainActor
    func testToolbarUndoAndRedoFixupInLight() { checkToolbarUndo(dark: false) }
}

final class Spike0613ToolbarUndoDarkUITests: Spike0613ToolbarUndoSupport {
    @MainActor
    func testToolbarUndoAndRedoFixupInDark() { checkToolbarUndo(dark: true) }
}
