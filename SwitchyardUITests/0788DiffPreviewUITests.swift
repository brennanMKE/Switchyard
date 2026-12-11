// 0788DiffPreviewUITests.swift
//
// #0788: a binary change Quick Look or ImageIO can render, and an SVG, show
// their Before and After instead of "Binary file" -- in the Changes view's
// unstaged diff and in a commit's changes window. The fixture
// (scripts/uitest-fixtures/make-images-fixture.sh) commits a PNG, an SVG and
// a PDF, modifies all three, then modifies the PNG and the SVG again in the
// working tree.

import AppKit
import XCTest

enum UITestImagesFixture {
    static let repositoryPath = "/Users/admin/uitest-images-repo"
    static let png = "pic.png"
    static let svg = "icon.svg"
    static let pdf = "page.pdf"
    static let modifySubject = "0788 modify images"
}

final class Spike0788DiffPreviewUITests: XCTestCase {
    @MainActor
    func testImagesShowBeforeAndAfter() {
        let app = XCUIApplication()
        app.launchWithRemoteFixture(UITestImagesFixture.repositoryPath)
        let window = app.windows.firstMatch

        // The unstaged PNG: Before (the committed 128×80) and After (the
        // working tree's 160×100), not "Binary file".
        let png = app.changesRow(UITestImagesFixture.png, staged: false)
        XCTAssertTrue(png.waitFast(timeout: 30), "pic.png is not listed as unstaged")
        png.click()
        XCTAssertTrue(preview("before", UITestImagesFixture.png, in: window).waitFast(timeout: 30),
                      "the unstaged pic.png shows no Before image")
        XCTAssertTrue(preview("after", UITestImagesFixture.png, in: window).exists,
                      "the unstaged pic.png shows no After image")
        XCTAssertTrue(window.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "160 × 100 px")).firstMatch.exists,
                      "the After image is not labelled 160 × 100 px")
        XCTAssertFalse(window.staticTexts["Binary file"].exists, "pic.png still reads Binary file")
        // The pixels, not only the elements: the committed blob is blue, the
        // working tree's file green (a lazily decoded blob drew as nothing).
        expect(preview("before", UITestImagesFixture.png, in: window), is: .blue, in: window, "unstaged pic.png Before")
        expect(preview("after", UITestImagesFixture.png, in: window), is: .green, in: window, "unstaged pic.png After")
        shot(window, "0788-unstaged-png")

        // The unstaged SVG: both images, and its text diff below them.
        app.changesRow(UITestImagesFixture.svg, staged: false).click()
        XCTAssertTrue(preview("before", UITestImagesFixture.svg, in: window).waitFast(timeout: 30),
                      "the unstaged icon.svg shows no Before image")
        XCTAssertTrue(preview("after", UITestImagesFixture.svg, in: window).exists,
                      "the unstaged icon.svg shows no After image")
        XCTAssertTrue(app.text(containing: "fill=\"green\"").waitFast(timeout: 10),
                      "icon.svg's text diff is gone")
        shot(window, "0788-unstaged-svg")

        // The commit's changes window: all three files, Before and After.
        let row = app.historyRows(containing: UITestImagesFixture.modifySubject).firstMatch
        XCTAssertTrue(row.waitFast(timeout: 30), "no History row for the modify commit")
        row.doubleClick()
        let changes = app.windows.matching(NSPredicate(
            format: "title CONTAINS %@", UITestImagesFixture.modifySubject)).firstMatch
        XCTAssertTrue(changes.waitFast(timeout: 30), "double-clicking the row opened no changes window")
        for path in [UITestImagesFixture.svg, UITestImagesFixture.pdf, UITestImagesFixture.png] {
            // Selecting the file in the list scrolls its diff to the top.
            let listed = changes.outlines.staticTexts[path].exists
                ? changes.outlines.staticTexts[path] : changes.tables.staticTexts[path]
            if listed.exists { listed.click() }
            XCTAssertTrue(preview("before", path, in: changes).waitFast(timeout: 30),
                          "the commit's \(path) shows no Before image")
            XCTAssertTrue(preview("after", path, in: changes).waitFast(timeout: 10),
                          "the commit's \(path) shows no After image")
            if path != UITestImagesFixture.pdf {
                // red before, blue after, for both the PNG and the SVG.
                expect(preview("before", path, in: changes), is: .red, in: changes, "the commit's \(path) Before")
                expect(preview("after", path, in: changes), is: .blue, in: changes, "the commit's \(path) After")
            }
            shot(changes, "0788-commit-\(path)")
        }
        XCTAssertFalse(changes.staticTexts["Binary file"].exists, "a previewed file still reads Binary file")
    }

    @MainActor
    private func preview(_ side: String, _ path: String, in scope: XCUIElement) -> XCUIElement {
        scope.descendants(matching: .any).matching(identifier: "diff-preview-\(side)-\(path)").firstMatch
    }

    enum Hue { case red, green, blue }

    /// The mean colour of a 6-point square at `image`'s centre, taken from a
    /// screenshot of `window`, is mostly `hue`.
    @MainActor
    private func expect(_ image: XCUIElement, is hue: Hue, in window: XCUIElement, _ what: String,
                        file: StaticString = #filePath, line: UInt = #line) {
        let frame = image.frame
        let rect = CGRect(x: frame.midX - 3, y: frame.midY - 3, width: 6, height: 6)
        let shot = window.screenshot()
        guard let cg = shot.image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            XCTFail("\(what): no screenshot", file: file, line: line)
            return
        }
        let scale = CGFloat(cg.width) / window.frame.width
        let pixels = CGRect(x: (rect.minX - window.frame.minX) * scale, y: (rect.minY - window.frame.minY) * scale,
                            width: rect.width * scale, height: rect.height * scale).integral
        guard let crop = cg.cropping(to: pixels) else {
            XCTFail("\(what): the image is off the window (\(frame))", file: file, line: line)
            return
        }
        let bitmap = NSBitmapImageRep(cgImage: crop)
        var (r, g, b) = (0.0, 0.0, 0.0)
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                guard let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                r += Double(c.redComponent); g += Double(c.greenComponent); b += Double(c.blueComponent)
            }
        }
        let n = Double(max(bitmap.pixelsWide * bitmap.pixelsHigh, 1))
        (r, g, b) = (r / n, g / n, b / n)
        let (mine, others) = switch hue {
        case .red: (r, max(g, b))
        case .green: (g, max(r, b))
        case .blue: (b, max(r, g))
        }
        XCTAssertGreaterThan(mine - others, 0.25,
                             "\(what) is not \(hue) at its centre (r \(r), g \(g), b \(b))", file: file, line: line)
    }

    @MainActor
    private func shot(_ element: XCUIElement, _ name: String) {
        let attachment = XCTAttachment(screenshot: element.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
