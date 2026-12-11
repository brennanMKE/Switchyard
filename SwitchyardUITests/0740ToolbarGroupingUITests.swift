// 0740ToolbarGroupingUITests.swift
//
// #0740: on macOS 26/27's glass toolbar, 0.5.0 put Undo in a capsule of
// its own, the Recent Operations menu in another, and Redo in one capsule
// with Fetch, Pull, Push and Open…; the branch control's capsule clipped
// "in sync". This launches pull-repo (remote-main, in sync with
// origin/remote-main through a local bare origin — no network), keeps
// toolbar screenshots at the window's default size and at the minimum
// width, Light and Dark, and checks the frames: Undo, the menu and Redo
// abut with nothing between them, and Fetch starts a separate group.
// Each appearance is its own class: a second launch in one session opens
// no window (#0613). Run it per class (`UITEST_PER_CLASS=1`): in one batch
// the class after a resized window's opened no window (0740-run1).

import AppKit
import XCTest

class Spike0740ToolbarGroupingSupport: XCTestCase {
    @MainActor
    func checkToolbar(dark: Bool, name: String) {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UITestRemoteFixture.pullRepository, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
            // No AppKit restored state (UITestSupport's launch-count quirk):
            // in 0740-run1 and -run2 every Light launch opened no window.
            + ["-ApplePersistenceIgnoreState", "YES"]
        app.launch()
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitFast(timeout: 60), "the app opened no window")
        let status = app.descendants(matching: .any).matching(identifier: "toolbar-branch-status").firstMatch
        XCTAssertTrue(status.waitFast(timeout: 30), "the toolbar has no branch status")
        let redo = app.buttons.matching(identifier: "toolbar-redo").firstMatch
        XCTAssertTrue(redo.waitFast(timeout: 30), "the toolbar has no Redo")

        let defaultWidth = window.frame.width
        check(app, window, "\(name)-default")
        resize(window, toWidth: 900)
        check(app, window, "\(name)-narrow")
        // Leave the window as it opened, for whatever class runs next.
        resize(window, toWidth: defaultWidth)
    }

    @MainActor
    private func check(_ app: XCUIApplication, _ window: XCUIElement, _ label: String) {
        app.dismissBackgroundActivityBanner()
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).hover()
        usleep(1_000_000)
        keep(window.screenshot(), "0740-\(label)-window")
        let toolbar = app.toolbars.firstMatch
        if toolbar.exists { keep(toolbar.screenshot(), "0740-\(label)-toolbar") }

        let ids = ["toolbar-branch", "toolbar-branch-status", "toolbar-undo", "toolbar-undo-list",
                   "toolbar-redo", "toolbar-fetch", "toolbar-pull", "toolbar-push", "toolbar-open"]
        var frames: [String: CGRect] = [:]
        for id in ids {
            let element = app.descendants(matching: .any).matching(identifier: id).firstMatch
            frames[id] = element.exists ? element.frame : .null
            print("0740FRAME \(label) window=\(window.frame.width) \(id) \(frames[id]!)")
        }
        if toolbar.exists { print("0740TREE \(label)\n\(toolbar.debugDescription)") }

        guard let undo = frames["toolbar-undo"], let list = frames["toolbar-undo-list"],
              let redo = frames["toolbar-redo"], let fetch = frames["toolbar-fetch"],
              !undo.isNull, !list.isNull, !redo.isNull, !fetch.isNull else {
            XCTFail("\(label): a toolbar item is missing")
            return
        }
        // One journal group: Undo, the menu and Redo abut, in that order.
        XCTAssertLessThanOrEqual(undo.maxX, list.minX + 1, "\(label): the menu is not right after Undo")
        XCTAssertLessThanOrEqual(list.maxX, redo.minX + 1, "\(label): Redo is not right after the menu")
        XCTAssertLessThanOrEqual(redo.minX - undo.maxX, list.width + 4,
                                 "\(label): Undo, the menu and Redo do not abut")
        for id in ["toolbar-fetch", "toolbar-pull", "toolbar-push", "toolbar-open"] {
            guard let frame = frames[id], !frame.isNull else { continue }
            XCTAssertFalse(frame.midX > undo.minX && frame.midX < redo.maxX,
                           "\(label): \(id) sits between Undo and Redo")
        }
        // The remote buttons start a group of their own: a wider gap after
        // Redo than between the journal's own items.
        let journalGap = max(list.minX - undo.maxX, redo.minX - list.maxX)
        XCTAssertGreaterThan(fetch.minX - redo.maxX, journalGap + 4,
                             "\(label): Fetch is not separated from Redo")
        // The branch status is laid out whole and ends before Undo. (XCUI
        // reports the text's frame, not the capsule's clip, so the clipping
        // itself is judged from the kept screenshots.)
        if let statusFrame = frames["toolbar-branch-status"], !statusFrame.isNull {
            XCTAssertLessThan(statusFrame.maxX, undo.minX, "\(label): the branch status runs into Undo")
            let font = NSFont.systemFont(ofSize: 12)
            let textWidth = ("in sync" as NSString).size(withAttributes: [.font: font]).width
            XCTAssertGreaterThanOrEqual(statusFrame.width, textWidth - 1,
                                        "\(label): the branch status is narrower than its text")
        }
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

final class Spike0740ToolbarGroupingLightUITests: Spike0740ToolbarGroupingSupport {
    @MainActor func testToolbarGroupsInLight() { checkToolbar(dark: false, name: "light") }
}

final class Spike0740ToolbarGroupingDarkUITests: Spike0740ToolbarGroupingSupport {
    @MainActor func testToolbarGroupsInDark() { checkToolbar(dark: true, name: "dark") }
}
