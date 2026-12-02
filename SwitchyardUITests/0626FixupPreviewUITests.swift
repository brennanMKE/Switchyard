// 0626FixupPreviewUITests.swift
//
// #0626 (umbrella #0621, guide §11 decision 50): with the pointer over the
// bubble's Fixup button, the map draws a bracket from the selected commit to
// its parent and rings every commit above that will get a new id; moving
// the pointer off clears it. Hovering changes nothing in git. On the
// fixture's "stack" (one ← two ← split ← tip), "stack two" folds into
// "stack one" and "stack split" and "stack tip" are rewritten. Light and
// Dark are separate classes: a second launch in one session opens no window
// (#0606).

import AppKit
import XCTest

class Spike0626FixupPreviewSupport: Spike0615BubbleActionsSupport {
    @MainActor
    func checkPreview(copy: String, dark: Bool) {
        let repo = GitRepo(path: HistoryFixture.path(copy))
        let before = GitStateSnapshot(repo)
        XCTAssertEqual(repo.headBranch(), "stack", "the fixture copy is not on stack")

        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", HistoryFixture.path(copy), "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 60), "the app opened no window")
        let window = app.windows.firstMatch

        app.selectHistoryRow(subject: HistoryFixture.stackTwo)
        let fixup = bubbleButton(app, "map-bubble-fixupIntoParent")
        XCTAssertTrue(fixup.waitForExistence(timeout: 10), "the bubble has no Fixup button")
        XCTAssertTrue(fixup.isEnabled, "Fixup is disabled on “stack two”")
        let bracket = window.descendants(matching: .any).matching(identifier: "map-fixup-bracket").firstMatch
        let rings = window.descendants(matching: .any).matching(identifier: "map-fixup-rewritten")
        XCTAssertFalse(bracket.exists, "a fixup preview shows before Fixup is hovered")

        // 1. Hover: the bracket names the fold, and the two commits above are ringed.
        fixup.hover()
        XCTAssertTrue(bracket.waitForExistence(timeout: 10), "hovering Fixup drew no preview")
        XCTAssertEqual(
            bracket.label,
            "Fixup preview: “\(HistoryFixture.stackTwo)” folds into “\(HistoryFixture.stackOne)”; "
                + "2 commits above get new IDs")
        XCTAssertEqual(
            Set(rings.allElementsBoundByIndex.map(\.label)),
            ["New ID: \(HistoryFixture.stackTip)", "New ID: \(HistoryFixture.stackSplit)"],
            "the ringed commits are not the two above “stack two”")

        // The bracket spans the commit's node and its parent's.
        let commitNode = app.historyRows(containing: HistoryFixture.stackTwo).firstMatch
        let parentNode = app.historyRows(containing: HistoryFixture.stackOne).firstMatch
        XCTAssertTrue(parentNode.exists, "no node for “stack one”")
        XCTAssertLessThanOrEqual(bracket.frame.minY, commitNode.frame.midY, "the bracket starts below “stack two”")
        XCTAssertGreaterThanOrEqual(bracket.frame.maxY, parentNode.frame.midY, "the bracket stops above “stack one”")

        // It is drawn in orange in either appearance: the spine, 14 pt left
        // of the lane, between the two nodes.
        let shot = window.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = dark ? "0626-fixup-preview-dark" : "0626-fixup-preview-light"
        attachment.lifetime = .keepAlways
        add(attachment)
        let spine = CGRect(
            x: commitNode.frame.midX - 14 - 1.5, y: commitNode.frame.midY + 3,
            width: 3, height: max(parentNode.frame.midY - commitNode.frame.midY - 6, 1))
        let warmth = meanRedMinusBlue(of: shot, window: window.frame, rect: spine)
        XCTAssertGreaterThan(warmth, 0.25, "no orange bracket spine at \(spine) (red − blue \(warmth))")

        // 2. Off the button: the preview clears.
        app.staticTexts["map-bubble-subject"].hover()
        XCTAssertTrue(bracket.waitForNonExistence(timeout: 10), "the preview stayed after the pointer left Fixup")
        XCTAssertEqual(rings.count, 0, "rings stayed after the pointer left Fixup")

        // 3. Hovering is not doing: git is exactly as it was.
        XCTAssertEqual(GitStateSnapshot(repo), before, "hovering Fixup changed the repository")
    }

    /// Mean (red − blue) of `rect`, in screen points, inside a screenshot of
    /// the window whose frame is `window`: about 1 for systemOrange, about 0
    /// for any grey background.
    @MainActor
    func meanRedMinusBlue(of shot: XCUIScreenshot, window: CGRect, rect: CGRect) -> Double {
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
                total += Double(color?.redComponent ?? 0) - Double(color?.blueComponent ?? 0)
            }
        }
        return total / Double(bitmap.pixelsWide * bitmap.pixelsHigh)
    }
}

final class Spike0626FixupPreviewLightUITests: Spike0626FixupPreviewSupport {
    @MainActor
    func testHoveringFixupPreviewsTheFoldInLight() { checkPreview(copy: "fixup-preview-light", dark: false) }
}

final class Spike0626FixupPreviewDarkUITests: Spike0626FixupPreviewSupport {
    @MainActor
    func testHoveringFixupPreviewsTheFoldInDark() { checkPreview(copy: "fixup-preview-dark", dark: true) }
}
