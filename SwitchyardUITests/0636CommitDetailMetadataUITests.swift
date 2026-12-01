// 0636CommitDetailMetadataUITests.swift
//
// #0636 (umbrella #0632, guide §11 decision 50): the Detail pane shows a
// commit's trailers once -- in the Trailers section, never again as body
// text -- and shows no signature row for an unsigned commit. Before #0636 a
// subject-plus-trailers message (screenshot 06) rendered both trailers twice
// and every unsigned commit read "No signature". Run once in Light and once
// in Dark: a second launch in one session opens no window (UITestSupport's
// launch-count quirk), so each appearance is its own class and its own run.

import AppKit
import XCTest

class Spike0636CommitDetailMetadataSupport: XCTestCase {
    static let subject = "0636 trailers only"
    static let coAuthor = "Co-Authored-By: Spike Author <spike@example.invalid>"
    static let session = "Claude-Session: https://example.invalid/session_0636"

    @MainActor
    func checkDetail(dark: Bool) {
        // A commit whose message is a subject, a blank line and two trailers
        // -- the shape that duplicated. Each spike runs in its own clone with
        // a freshly generated fixture, so this commit touches no other spike.
        let repo = GitRepo(path: UITestFixture.repositoryPath)
        repo.git("commit", "--allow-empty", "-m", Self.subject, "-m", "\(Self.coAuthor)\n\(Self.session)")
        XCTAssertEqual(repo.git("log", "-1", "--format=%G?"), "N", "the spike commit is unexpectedly signed")

        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UITestFixture.repositoryPath, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 60), "the app opened no window")

        app.selectHistoryRow(subject: Self.subject)
        let trailerRows = app.staticTexts.matching(identifier: "commit-detail-trailer")
        XCTAssertTrue(trailerRows.firstMatch.waitForExistence(timeout: 30), "the Detail pane shows no trailers")

        // Trailers once: two trailer rows, and no body text repeating them.
        XCTAssertEqual(trailerRows.count, 2, "expected one row per trailer")
        XCTAssertFalse(app.staticTexts["commit-detail-body"].exists,
                       "the body repeats the trailers: \(text(app.staticTexts["commit-detail-body"]))")
        let coAuthorTexts = app.staticTexts.matching(NSPredicate(
            format: "value CONTAINS %@ OR label CONTAINS %@", "spike@example.invalid", "spike@example.invalid"))
        XCTAssertEqual(coAuthorTexts.count, 1, "the Co-Authored-By trailer is shown more than once")

        // Unsigned: no signature row at all.
        XCTAssertFalse(app.staticTexts["commit-detail-signature"].exists, "an unsigned commit shows a signature row")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(
            format: "value == 'No signature' OR label == 'No signature'")).firstMatch.exists,
                       "an unsigned commit still reads \"No signature\"")

        // Light or Dark: the pane's background, sampled just left of the
        // first trailer row, follows the appearance.
        let window = app.windows.firstMatch
        let shot = window.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = dark ? "0636-detail-dark" : "0636-detail-light"
        attachment.lifetime = .keepAlways
        add(attachment)
        let row = trailerRows.firstMatch.frame
        let strip = CGRect(x: row.minX - 8, y: row.minY, width: 4, height: row.height)
        let luminance = meanLuminance(of: shot, window: window.frame, rect: strip)
        if dark {
            XCTAssertLessThan(luminance, 0.45, "the Detail pane is light in Dark mode (luminance \(luminance))")
        } else {
            XCTAssertGreaterThan(luminance, 0.55, "the Detail pane is dark in Light mode (luminance \(luminance))")
        }
    }

    /// A static text's string: macOS puts it in `value` or `label`.
    @MainActor
    func text(_ element: XCUIElement) -> String {
        guard element.exists else { return "" }
        if let value = element.value as? String, !value.isEmpty { return value }
        return element.label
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

final class Spike0636CommitDetailMetadataLightUITests: Spike0636CommitDetailMetadataSupport {
    @MainActor
    func testTrailersOnceNoSignatureInLight() { checkDetail(dark: false) }
}

final class Spike0636CommitDetailMetadataDarkUITests: Spike0636CommitDetailMetadataSupport {
    @MainActor
    func testTrailersOnceNoSignatureInDark() { checkDetail(dark: true) }
}
