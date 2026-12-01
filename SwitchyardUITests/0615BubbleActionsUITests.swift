// 0615BubbleActionsUITests.swift
//
// #0615 (umbrella #0612, guide §11 decision 50): the selected commit's bubble
// carries Fixup, Squash, Edit Message and Quick View, enabled by the Commit
// menu's own rules; clicking Fixup folds the commit into its parent, and so
// does F alone with the map focused (Brennan, 2026-11-30: "F key is what
// GitUp does"). Each is checked against git, then taken back with
// Edit ▸ Undo Fixup. Light and Dark are separate classes — a second launch
// in one session opens no window (#0606) — so the button click runs in
// Light and the F key in Dark.

import AppKit
import XCTest

class Spike0615BubbleActionsSupport: Spike0606CommitBubbleSupport {
    /// A button on the bubble, by its accessibility identifier, scoped to
    /// the window (an unscoped query also matches Touch Bar copies).
    @MainActor
    func bubbleButton(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.windows.firstMatch.buttons[identifier]
    }

    /// Launches on `copy`, selects "stack tip", checks the four buttons and
    /// the bubble's appearance, runs `fixup`, then asserts the fold in git
    /// and that Edit ▸ Undo Fixup restores the repository.
    @MainActor
    func checkFixup(copy: String, dark: Bool, fixup: (XCUIApplication) -> Void) {
        let repo = GitRepo(path: HistoryFixture.path(copy))
        let before = GitStateSnapshot(repo)
        let beforeGraph = repo.graph("stack")
        let tip = repo.oid("stack")
        let grandparent = repo.oid("stack~2")
        let tipTree = repo.treeOid("stack")
        XCTAssertEqual(repo.headBranch(), "stack", "the fixture copy is not on stack")

        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", HistoryFixture.path(copy), "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 60), "the app opened no window")

        // Two below the tip: Fixup is allowed (decision 46), Squash is not —
        // the same answer the Commit menu gives.
        app.selectHistoryRow(subject: HistoryFixture.stackTwo)
        let fixupButton = bubbleButton(app, "map-bubble-fixupIntoParent")
        let squashButton = bubbleButton(app, "map-bubble-squashIntoParent")
        XCTAssertTrue(fixupButton.waitForExistence(timeout: 10), "the bubble has no Fixup button")
        XCTAssertTrue(fixupButton.isEnabled, "Fixup is disabled on “stack two”")
        XCTAssertTrue(squashButton.exists, "the bubble has no Squash button")
        XCTAssertFalse(squashButton.isEnabled, "Squash is enabled two commits below the tip")
        XCTAssertTrue(bubbleButton(app, "map-bubble-editMessage").exists, "the bubble has no Edit Message button")
        XCTAssertTrue(bubbleButton(app, "map-bubble-quickView").exists, "the bubble has no Quick View button")
        app.keepScreenshot(dark ? "0615-squash-disabled-dark" : "0615-squash-disabled-light", in: self)

        // The tip: every rewrite button is enabled.
        app.selectHistoryRow(subject: HistoryFixture.stackTip)
        let subject = app.staticTexts["map-bubble-subject"]
        let followed = NSPredicate { _, _ in self.text(subject) == HistoryFixture.stackTip }
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: followed, object: nil)],
                                        timeout: 10), .completed, "the bubble does not name “stack tip”")
        XCTAssertTrue(squashButton.isEnabled, "Squash is disabled on the tip")

        // Light or Dark: the bubble's background follows the appearance,
        // sampled in the padding above its subject.
        let window = app.windows.firstMatch
        let shot = window.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = dark ? "0615-bubble-dark" : "0615-bubble-light"
        attachment.lifetime = .keepAlways
        add(attachment)
        let strip = CGRect(x: subject.frame.minX, y: subject.frame.minY - 7, width: subject.frame.width, height: 4)
        let luminance = meanLuminance(of: shot, window: window.frame, rect: strip)
        if dark {
            XCTAssertLessThan(luminance, 0.45, "the bubble is light in Dark mode (luminance \(luminance))")
        } else {
            XCTAssertGreaterThan(luminance, 0.55, "the bubble is dark in Light mode (luminance \(luminance))")
        }

        fixup(app)

        // Fixup moves `stack` twice (#0595), so wait for the folded result.
        XCTAssertTrue(
            repo.wait { repo.oid("stack") != tip && repo.headBranch() == "stack"
                && repo.parents(of: "stack") == [grandparent] },
            "the fold never landed on “stack two” — before:\n\(beforeGraph)\nafter:\n\(repo.graph("stack"))")
        XCTAssertEqual(repo.treeOid("stack"), tipTree, "the fixup changed the tip's tree")
        XCTAssertEqual(repo.message(of: "stack"), HistoryFixture.stackSplit,
                       "Fixup did not keep the parent's message")
        XCTAssertEqual(repo.porcelain(), "")
        app.keepScreenshot(dark ? "0615-fixed-up-dark" : "0615-fixed-up-light", in: self)

        app.chooseEditMenuItem("Undo Fixup")
        repo.assertRestored(to: before, "Undo Fixup did not restore stack")
    }
}

final class Spike0615BubbleFixupLightUITests: Spike0615BubbleActionsSupport {
    @MainActor
    func testClickingFixupOnTheBubbleFoldsTheTip() {
        checkFixup(copy: "bubble-fixup", dark: false) { app in
            let button = self.bubbleButton(app, "map-bubble-fixupIntoParent")
            XCTAssertTrue(button.isEnabled, "Fixup is disabled on the tip")
            button.click()
        }
    }
}

final class Spike0615KeyFixupDarkUITests: Spike0615BubbleActionsSupport {
    @MainActor
    func testBareFFoldsTheTip() {
        checkFixup(copy: "key-fixup", dark: true) { app in
            app.typeKey("f", modifierFlags: [])
        }
    }
}
