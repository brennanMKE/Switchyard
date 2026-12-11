// 0788DiffPreviewUITests.swift
//
// #0788: a binary change Quick Look or ImageIO can render, and an SVG, show
// their Before and After instead of "Binary file" -- in the Changes view's
// unstaged diff and in a commit's changes window. The fixture
// (scripts/uitest-fixtures/make-images-fixture.sh) commits a PNG, an SVG and
// a PDF, modifies all three, then modifies the PNG and the SVG again in the
// working tree.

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
            shot(changes, "0788-commit-\(path)")
        }
        XCTAssertFalse(changes.staticTexts["Binary file"].exists, "a previewed file still reads Binary file")
    }

    @MainActor
    private func preview(_ side: String, _ path: String, in scope: XCUIElement) -> XCUIElement {
        scope.descendants(matching: .any).matching(identifier: "diff-preview-\(side)-\(path)").firstMatch
    }

    @MainActor
    private func shot(_ element: XCUIElement, _ name: String) {
        let attachment = XCTAttachment(screenshot: element.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
