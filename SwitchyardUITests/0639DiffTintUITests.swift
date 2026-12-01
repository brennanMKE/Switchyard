// 0639DiffTintUITests.swift
//
// #0639 (umbrella #0637, guide §11 decision 50): the diff's add and remove
// line tints are drawn from explicit light and dark values. Samples the row
// between the line-number gutter and `-foo();` / `+if ready {` in
// code.txt's diff -- red over green for the removal, green over red for the addition,
// light in Light and dark in Dark -- and attaches the diff and the map in
// each appearance. Contrast ratios are BranchColorContrastTests' job; this
// checks the values reach the screen. One class per appearance, one launch
// each (#0606's note on why).

import AppKit
import XCTest

class Spike0639DiffTintSupport: XCTestCase {
    @MainActor
    func checkTints(dark: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UITestDiffOptionsFixture.repositoryPath, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 60), "the app opened no window")
        let appearance = dark ? "dark" : "light"

        let code = app.changesRow(UITestDiffOptionsFixture.code, staged: false)
        XCTAssertTrue(code.waitForExistence(timeout: 30), "code.txt is not listed")
        code.click()
        // The hunk's first edit: `foo();` (old line 12) became `if ready {`
        // (new line 12).
        let added = app.staticTexts["+if ready {"]
        let removed = app.staticTexts["-foo();"]
        XCTAssertTrue(added.waitForExistence(timeout: 30), "the diff does not show the addition")
        XCTAssertTrue(removed.exists, "the diff does not show the removal")
        let gutters = app.staticTexts.matching(identifier: "diff-line-numbers")
        func gutter(_ reads: String) -> XCUIElement {
            gutters.matching(NSPredicate(format: "label == %@ OR value == %@", reads, reads)).firstMatch
        }

        // The diff pane is short and the edit sits below its fold (measured
        // in the VM); an element clipped by the scroll view still reports
        // isHittable, so go by frames. Scroll the pane, at its first line, in
        // small steps until the removed line is near the pane's top -- just
        // under the Diff Options bar -- with the added line below it.
        let options = window.descendants(matching: .any).matching(identifier: "diff-options").firstMatch
        XCTAssertTrue(options.exists, "no Diff Options menu")
        let first = gutter("old line 9, new line 9")
        XCTAssertTrue(first.exists, "no gutter reads old line 9, new line 9")
        let pane = window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: first.frame.midX - window.frame.minX, dy: first.frame.midY - window.frame.minY))
        let top = options.frame.maxY + 2
        for _ in 0..<40 where removed.frame.minY > top + 40 {
            pane.scroll(byDeltaX: 0, deltaY: -5)
        }
        XCTAssertTrue(removed.frame.minY >= top && removed.frame.minY <= top + 40
                      && added.frame.minY > removed.frame.minY && added.frame.maxY <= top + 80,
                      "the edit is not at the top of the diff pane (options \(options.frame), "
                      + "removed \(removed.frame), added \(added.frame))")
        let shot = window.screenshot()
        attach(shot, "0639-diff-\(appearance)")

        // The tint spans the row. Its text and its line-number gutter can
        // both report the row's full width, so sample the 8-pt gap between
        // the gutter and the line (`DiffLineView`'s HStack spacing), which
        // holds no glyph.
        func strip(_ line: XCUIElement, _ reads: String) -> CGRect {
            let number = gutter(reads)
            XCTAssertTrue(number.exists, "no gutter reads \(reads)")
            let gap = line.frame.minX - number.frame.maxX
            XCTAssertGreaterThan(gap, 3, "no gap between gutter \(number.frame) and line \(line.frame)")
            return CGRect(x: number.frame.maxX + 1, y: line.frame.midY - 2, width: max(1, gap - 2), height: 4)
        }
        let plus = meanColor(of: shot, window: window.frame, rect: strip(added, "new line 12"))
        let minus = meanColor(of: shot, window: window.frame, rect: strip(removed, "old line 12"))
        XCTAssertGreaterThan(plus.green - plus.red, 0.04, "the added row is not green-tinted (\(plus))")
        XCTAssertGreaterThan(minus.red - minus.green, 0.04, "the removed row is not red-tinted (\(minus))")
        for (name, color) in [("added", plus), ("removed", minus)] {
            if dark {
                XCTAssertLessThan(color.luminance, 0.3, "the \(name) row is light in Dark (\(color))")
            } else {
                XCTAssertGreaterThan(color.luminance, 0.8, "the \(name) row is dark in Light (\(color))")
            }
        }

        // The map's lanes in the same appearance, for the record.
        app.typeKey("1", modifierFlags: .command)
        attach(window.screenshot(), "0639-map-\(appearance)")
    }

    struct Mean: CustomStringConvertible {
        var red = 0.0, green = 0.0, blue = 0.0
        var luminance: Double { 0.2126 * red + 0.7152 * green + 0.0722 * blue }
        var description: String { String(format: "r %.3f g %.3f b %.3f", red, green, blue) }
    }

    /// The mean sRGB colour of `rect` (screen points) in a window screenshot.
    func meanColor(of shot: XCUIScreenshot, window: CGRect, rect: CGRect) -> Mean {
        guard let image = shot.image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return Mean() }
        let scale = CGFloat(image.width) / window.width
        let pixels = CGRect(x: (rect.minX - window.minX) * scale, y: (rect.minY - window.minY) * scale,
                            width: rect.width * scale, height: rect.height * scale).integral
        guard let crop = image.cropping(to: pixels) else { return Mean() }
        let bitmap = NSBitmapImageRep(cgImage: crop)
        guard bitmap.pixelsWide > 0, bitmap.pixelsHigh > 0 else { return Mean() }
        var sum = Mean()
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                sum.red += Double(color.redComponent)
                sum.green += Double(color.greenComponent)
                sum.blue += Double(color.blueComponent)
            }
        }
        let count = Double(bitmap.pixelsWide * bitmap.pixelsHigh)
        return Mean(red: sum.red / count, green: sum.green / count, blue: sum.blue / count)
    }

    @MainActor
    private func attach(_ shot: XCUIScreenshot, _ name: String) {
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

final class Spike0639DiffTintLightUITests: Spike0639DiffTintSupport {
    @MainActor
    func testTheTintsInLight() { checkTints(dark: false) }
}

final class Spike0639DiffTintDarkUITests: Spike0639DiffTintSupport {
    @MainActor
    func testTheTintsInDark() { checkTints(dark: true) }
}
