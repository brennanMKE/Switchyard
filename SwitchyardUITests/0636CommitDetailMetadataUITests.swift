// 0636CommitDetailMetadataUITests.swift
//
// #0636 (umbrella #0632, guide §11 decision 50): the Detail pane shows a
// commit's trailers once -- in the Trailers section, never again as body
// text -- and shows no signature row for an unsigned commit. Before #0636 a
// subject-plus-trailers message (screenshot 06) rendered both trailers twice
// and every unsigned commit read "No signature". Run once in Light and once
// in Dark: a second launch in one session opens no window (UITestSupport's
// launch-count quirk), so each appearance is its own class and its own run.
//
// #0690 (from #0641 and #0644): the same selection also checks the author
// date, relative in the map bubble's id/author line and absolute on its own
// line under the Detail pane's id/author line. The text is unit-tested
// (`BranchMapBubbleTests`, `CommitDetailDateTests`); this checks it is drawn.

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
        let authorTime = TimeInterval(repo.git("log", "-1", "--format=%at")) ?? -1
        XCTAssertGreaterThan(authorTime, 0, "could not read the spike commit's author time")

        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UITestFixture.repositoryPath, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitFast(timeout: 60), "the app opened no window")

        app.selectHistoryRow(subject: Self.subject)
        let trailerRows = app.staticTexts.matching(identifier: "commit-detail-trailer")
        XCTAssertTrue(trailerRows.firstMatch.waitFast(timeout: 30), "the Detail pane shows no trailers")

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

        checkBubbleDate(app, authorTime: authorTime)
        checkDetailDate(app, authorTime: authorTime)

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

    /// #0641: the bubble's id/author line ends with the author date, relative.
    @MainActor
    func checkBubbleDate(_ app: XCUIApplication, authorTime: TimeInterval) {
        let date = app.staticTexts["map-bubble-date"]
        XCTAssertTrue(date.waitFast(timeout: 10), "the bubble shows no date")
        let shown = text(date)

        // The app formatted it a moment ago; accept what the same formatter
        // prints for any "now" in the last two minutes, so a minute ticking
        // over between the two cannot fail the run.
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        let commitDate = Date(timeIntervalSince1970: authorTime)
        let now = Date()
        let candidates = Set((0...120).map {
            formatter.localizedString(for: commitDate, relativeTo: now.addingTimeInterval(-TimeInterval($0)))
        })
        XCTAssertTrue(candidates.contains(shown),
                      "the bubble's date reads \"\(shown)\", expected one of \(candidates.sorted())")

        // The date shares the id/author line: same row, right of the author.
        let author = app.staticTexts["map-bubble-author"]
        XCTAssertEqual(date.frame.midY, author.frame.midY, accuracy: 4, "the date is not on the id/author line")
        XCTAssertGreaterThanOrEqual(date.frame.minX, author.frame.maxX, "the date is not right of the author")
    }

    /// #0644: the Detail pane shows the author date, absolute, on its own
    /// line directly under the id/author line.
    @MainActor
    func checkDetailDate(_ app: XCUIApplication, authorTime: TimeInterval) {
        // The app and the runner share the VM's locale and time zone, so the
        // same style formats the same string.
        let expected = Date(timeIntervalSince1970: authorTime)
            .formatted(Date.FormatStyle(date: .abbreviated, time: .shortened))
        let date = app.staticTexts["commit-detail-date"]
        XCTAssertTrue(date.waitFast(timeout: 30), "the Detail pane shows no date")
        XCTAssertEqual(text(date), expected, "the Detail pane's date")

        // The author still fits on one line (a single caption line is under
        // 20 pt tall; the first plan of #0644 wrapped it to two).
        let author = app.staticTexts["commit-detail-author"]
        XCTAssertTrue(author.exists, "the Detail pane shows no author")
        XCTAssertGreaterThanOrEqual(date.frame.minY, author.frame.maxY - 1, "the date is not below the id/author line")
        XCTAssertLessThan(date.frame.minY - author.frame.maxY, 20, "the date is not directly under the id/author line")
        XCTAssertLessThan(author.frame.height, 20, "the author wraps (height \(author.frame.height))")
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
