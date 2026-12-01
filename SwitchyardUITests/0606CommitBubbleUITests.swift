// 0606CommitBubbleUITests.swift
//
// #0606 (umbrella #0605, guide §11 decision 50): selecting a commit on the
// map shows a bubble beside its node -- subject, short id, author, local and
// remote refs -- that never covers the node, follows the selection, and
// hides on Esc. Run once in Light and once in Dark: a second launch in one
// session opens no window (UITestSupport's launch-count quirk), so each
// appearance is its own class and its own run. Dark is set guest-wide with
// `defaults write -g AppleInterfaceStyle Dark` before the launch -- passing
// `-AppleInterfaceStyle Dark` as a launch argument opened no window at all
// (measured twice in the VM, 2026-11-30). The guest is a disposable clone.

import AppKit
import XCTest

class Spike0606CommitBubbleSupport: XCTestCase {
    /// Launches on the basic fixture in `dark` or Light, then walks the
    /// bubble: shown on select, beside the node, follows ↓, hidden by Esc.
    @MainActor
    func checkBubble(dark: Bool) {
        let repo = GitRepo(path: UITestFixture.repositoryPath)
        let tipOid = repo.oid(UITestFixture.branch)
        if dark { setGuestAppearance(dark: true) }
        let app = XCUIApplication()
        app.launchWithFixtureRepository()

        let subject = app.staticTexts["map-bubble-subject"]
        XCTAssertTrue(app.historyRows(containing: UITestFixture.tipSubject).firstMatch.waitForExistence(timeout: 30),
                      "the map did not load")
        XCTAssertFalse(subject.exists, "a bubble shows before any commit is selected")

        // Select the tip: the bubble names it, its id, author and refs.
        app.selectHistoryRow(subject: UITestFixture.tipSubject)
        XCTAssertTrue(subject.waitForExistence(timeout: 10), "selecting the tip showed no bubble")
        XCTAssertEqual(text(subject), UITestFixture.tipSubject)
        XCTAssertEqual(text(app.staticTexts["map-bubble-oid"]), String(tipOid.prefix(12)))
        XCTAssertEqual(text(app.staticTexts["map-bubble-author"]), UITestFixture.author)
        XCTAssertTrue(text(app.staticTexts["map-bubble-local"]).contains(UITestFixture.branch),
                      "the bubble's local refs do not name \(UITestFixture.branch)")
        XCTAssertTrue(text(app.staticTexts["map-bubble-remote"]).contains(UITestFixture.remoteBranch),
                      "the bubble's remote refs do not name \(UITestFixture.remoteBranch)")

        // Beside the node, never over it.
        let node = app.historyRows(containing: UITestFixture.tipSubject).firstMatch
        XCTAssertFalse(subject.frame.intersects(node.frame), "the bubble covers the selected node")
        XCTAssertEqual(subject.frame.minY, node.frame.midY, accuracy: 60, "the bubble is not beside its node")

        // Light or Dark: the bubble's background, sampled in the strip of
        // padding above its subject, follows the appearance.
        let window = app.windows.firstMatch
        let shot = window.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = dark ? "0606-bubble-dark" : "0606-bubble-light"
        attachment.lifetime = .keepAlways
        add(attachment)
        let strip = CGRect(x: subject.frame.minX, y: subject.frame.minY - 7, width: subject.frame.width, height: 4)
        let luminance = meanLuminance(of: shot, window: window.frame, rect: strip)
        if dark {
            XCTAssertLessThan(luminance, 0.45, "the bubble is light in Dark mode (luminance \(luminance))")
        } else {
            XCTAssertGreaterThan(luminance, 0.55, "the bubble is dark in Light mode (luminance \(luminance))")
        }

        // It follows the selection.
        app.typeKey(.downArrow, modifierFlags: [])
        let followed = NSPredicate { _, _ in self.text(subject) == UITestFixture.thirdSubject }
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: followed, object: nil)],
                                        timeout: 10), .completed,
                       "↓ moved the selection but the bubble still reads \(text(subject))")

        // Esc hides it and keeps the selection.
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(subject.waitForNonExistence(timeout: 10), "Esc did not hide the bubble")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(
            format: "value == %@ OR label == %@", UITestFixture.thirdSubject, UITestFixture.thirdSubject))
            .firstMatch.exists, "Esc dropped the selection along with the bubble")
    }

    /// Sets the guest's system appearance for apps launched after this.
    func setGuestAppearance(dark: Bool) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        process.arguments = dark ? ["write", "-g", "AppleInterfaceStyle", "Dark"]
                                 : ["delete", "-g", "AppleInterfaceStyle"]
        try? process.run()
        process.waitUntilExit()
    }

    override func tearDown() {
        setGuestAppearance(dark: false)
        super.tearDown()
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
        guard let crop = image.cropping(to: pixels), let bitmap = Optional(NSBitmapImageRep(cgImage: crop)),
              bitmap.pixelsWide > 0, bitmap.pixelsHigh > 0 else { return -1 }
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

final class Spike0606CommitBubbleLightUITests: Spike0606CommitBubbleSupport {
    @MainActor
    func testTheBubbleInLight() { checkBubble(dark: false) }
}

final class Spike0606CommitBubbleDarkUITests: Spike0606CommitBubbleSupport {
    @MainActor
    func testTheBubbleInDark() { checkBubble(dark: true) }
}
