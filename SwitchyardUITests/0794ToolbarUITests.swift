// 0794ToolbarUITests.swift
//
// #0794: the toolbar reads branch, status, network, journal —
//
//   ( ⑂ remote-main ⌄ )  in sync   ( Fetch  Pull  Push )   ( ↶  ↷  🕘⌄ )
//
// This launches pull-repo (remote-main, in sync with origin/remote-main
// through a local bare origin — no network), keeps toolbar and window
// screenshots at the window's default size and at the minimum width, Light
// and Dark, and checks the frames: the order, Fetch, Pull and Push wide
// enough to carry their titles, Undo and Redo adjacent and icon-sized with
// the Recent Operations menu after them, and no Open… button. Whether the
// status has no glass behind it is judged from the kept screenshots.
// Each appearance is its own class: a second launch in one session opens
// no window (#0613).

import XCTest

class Spike0794ToolbarSupport: XCTestCase {
    @MainActor
    func checkToolbar(dark: Bool, name: String) {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UITestRemoteFixture.pullRepository, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
            + ["-ApplePersistenceIgnoreState", "YES"]
        app.launch()
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitFast(timeout: 60), "the app opened no window")
        let status = app.descendants(matching: .any).matching(identifier: "toolbar-branch-status").firstMatch
        XCTAssertTrue(status.waitFast(timeout: 30), "the toolbar has no branch status")
        XCTAssertTrue(app.buttons.matching(identifier: "toolbar-redo").firstMatch.waitFast(timeout: 30),
                      "the toolbar has no Redo")
        // A toolbar `Text` exposes its accessibility label as the value (measured, #0794 round 2).
        XCTAssertEqual(status.value as? String, "in sync with origin", "the status's accessibility label is not the sentence")

        let defaultWidth = window.frame.width
        check(app, window, "\(name)-default", titled: true)
        resize(window, toWidth: 900)
        // At 900, pull-repo needs 670 pt titled and has 644, so the network
        // buttons are icons (measured).
        check(app, window, "\(name)-narrow", titled: false)
        resize(window, toWidth: defaultWidth)
    }

    @MainActor
    private func check(_ app: XCUIApplication, _ window: XCUIElement, _ label: String, titled: Bool) {
        app.dismissBackgroundActivityBanner()
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).hover()
        usleep(1_000_000)
        keep(window.screenshot(), "0794-\(label)-window")
        let toolbar = app.toolbars.firstMatch
        if toolbar.exists { keep(toolbar.screenshot(), "0794-\(label)-toolbar") }

        // Left to right, as `ToolbarLayout.Item.allCases`.
        let ids = ["toolbar-branch", "toolbar-branch-status", "toolbar-fetch", "toolbar-pull", "toolbar-push",
                   "toolbar-undo", "toolbar-redo", "toolbar-undo-list"]
        var frames: [CGRect] = []
        for id in ids {
            let element = app.descendants(matching: .any).matching(identifier: id).firstMatch
            guard element.exists else {
                XCTFail("\(label): \(id) is missing")
                return
            }
            frames.append(element.frame)
            print("0794FRAME \(label) window=\(window.frame.width) \(id) \(element.frame)")
        }
        if toolbar.exists { print("0794TREE \(label)\n\(toolbar.debugDescription)") }

        // The order, and nothing pushed past the window's edge.
        for index in 1..<ids.count {
            XCTAssertLessThanOrEqual(frames[index - 1].maxX, frames[index].minX + 1,
                                     "\(label): \(ids[index]) is not after \(ids[index - 1])")
        }
        XCTAssertLessThanOrEqual(frames[ids.count - 1].maxX, window.frame.maxX,
                                 "\(label): the toolbar runs past the window")
        XCTAssertFalse(app.buttons.matching(identifier: "toolbar-open").firstMatch.exists,
                       "\(label): the toolbar still has an Open… button")

        let fetch = frames[2], pull = frames[3], push = frames[4]
        let undo = frames[5], redo = frames[6], list = frames[7]
        // Titled network buttons: an icon alone was at most 41 pt (#0653).
        if titled {
            for (id, frame) in [("fetch", fetch), ("pull", pull), ("push", push)] {
                XCTAssertGreaterThan(frame.width, 55, "\(label): \(id) is \(frame.width) pt, too narrow for a title")
            }
        } else {
            for (id, frame) in [("fetch", fetch), ("pull", pull), ("push", push)] {
                XCTAssertLessThan(frame.width, 55, "\(label): \(id) is \(frame.width) pt, wider than icon only")
            }
        }
        // Titled Undo and Redo (#0794 round 2): titled they were 67 pt each (#0740).
        XCTAssertGreaterThan(undo.width, 55, "\(label): Undo is \(undo.width) pt, too narrow for a title")
        XCTAssertGreaterThan(redo.width, 55, "\(label): Redo is \(redo.width) pt, too narrow for a title")
        // One journal group, the menu last; the network group is apart.
        XCTAssertLessThanOrEqual(redo.minX - undo.maxX, 4, "\(label): Undo and Redo are not adjacent")
        XCTAssertLessThanOrEqual(list.minX - redo.maxX, 4, "\(label): the menu is not right after Redo")
        XCTAssertGreaterThan(undo.minX - push.maxX, max(redo.minX - undo.maxX, list.minX - redo.maxX) + 4,
                             "\(label): Undo is not separated from Push")

        // The names survive on the accessibility labels.
        XCTAssertEqual(app.buttons.matching(identifier: "toolbar-undo").firstMatch.label, "Undo")
        XCTAssertEqual(app.buttons.matching(identifier: "toolbar-pull").firstMatch.label, "Pull")
    }

    @MainActor
    private func keep(_ screenshot: XCUIScreenshot, _ name: String) {
        let shot = XCTAttachment(screenshot: screenshot)
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Drags the bottom-right corner until the window is `width` wide (#0574's route).
    @MainActor
    private func resize(_ window: XCUIElement, toWidth width: CGFloat) {
        for _ in 1...2 {
            let frame = window.frame
            if abs(frame.width - width) < 1 { return }
            let corner = window.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: frame.width - 3, dy: frame.height - 3))
            corner.press(forDuration: 0.6, thenDragTo: corner.withOffset(CGVector(dx: width - frame.width, dy: 0)))
            usleep(800_000)
        }
    }
}

final class Spike0794ToolbarLightUITests: Spike0794ToolbarSupport {
    @MainActor func testToolbarReadsBranchStatusNetworkJournalInLight() { checkToolbar(dark: false, name: "light") }
}

final class Spike0794ToolbarDarkUITests: Spike0794ToolbarSupport {
    @MainActor func testToolbarReadsBranchStatusNetworkJournalInDark() { checkToolbar(dark: true, name: "dark") }
}
