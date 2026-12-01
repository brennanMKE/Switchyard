// 0634SidebarBadgesUITests.swift
//
// #0634 (umbrella #0632, guide §11 decision 50): the sidebar's section
// titles share one heading style, Tags lists the newest five then
// "Show N more" (no row says "unknown": SidebarBadgeTests and
// BranchStatusTextTests pin that; this fixture has no default branch, so
// its rows carry no status at all). Run on the large-history
// fixture (1,000 tags, rel-0006…rel-6000), once in Light and once in Dark:
// a second launch in one session opens no window, so each appearance is
// its own class and its own run (see 0606CommitBubbleUITests.swift).
// The ↑N badge after a commit is Spike0571SidebarStatusUITests.

import AppKit
import XCTest

class Spike0634SidebarSupport: Spike0606CommitBubbleSupport {
    @MainActor
    func checkSidebar(dark: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UITestLargeHistoryFixture.repositoryPath, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 60), "the app opened no window")
        let sidebar = app.outlines.matching(
            NSPredicate(format: "label == 'Sidebar' OR identifier == 'Sidebar'")).firstMatch
        /// A sidebar row's text, scoped to the sidebar since the map's chips
        /// name the same tags. Rows carry their text in `value`.
        func row(_ name: String) -> XCUIElement {
            sidebar.staticTexts.matching(NSPredicate(format: "value == %@", name)).firstMatch
        }
        /// A heading's text: headings carry it in `label` with no value. A
        /// `staticTexts.matching(label == …).firstMatch` query found no
        /// heading in the VM although the hierarchy dump listed each one
        /// (measured twice), so this goes through the header CELL the way
        /// Spike0386 finds Remotes, then takes the cell's first text.
        func heading(_ name: String) -> XCUIElement {
            sidebar.cells.containing(NSPredicate(format: "label == %@", name))
                .element(boundBy: 0).staticTexts.element(boundBy: 0)
        }
        XCTAssertTrue(row("large-topic").waitForExistence(timeout: 60),
                      "the sidebar never listed the fixture's branches")

        // One heading style: a collapsible section's title (Branches, a
        // DisclosureGroup label) and a plain section's (Worktrees, a Section
        // header) are the same height. Before #0634 the ref titles were
        // body text and the others the smaller header style.
        let branches = heading("Branches")
        let worktrees = heading("Worktrees")
        XCTAssertTrue(branches.waitForExistence(timeout: 10), "no Branches heading")
        XCTAssertTrue(worktrees.waitForExistence(timeout: 10), "no Worktrees heading")
        XCTAssertEqual(branches.frame.height, worktrees.frame.height, accuracy: 1,
                       "Branches and Worktrees headings differ in style")

        // Tags: expand, then the newest five and "Show 995 more".
        let tagsHeader = sidebar.cells.containing(NSPredicate(format: "label == 'Tags'")).firstMatch
        XCTAssertTrue(tagsHeader.waitForExistence(timeout: 10), "no Tags header row")
        let tags = heading("Tags")
        XCTAssertEqual(tags.frame.height, worktrees.frame.height, accuracy: 1,
                       "Tags and Worktrees headings differ in style")
        tagsHeader.hover()
        tagsHeader.disclosureTriangles.firstMatch.tap()
        XCTAssertTrue(row("rel-6000").waitForExistence(timeout: 10),
                      "expanding Tags did not list the newest tag first")
        XCTAssertTrue(row("rel-5976").exists, "the fifth-newest tag is not listed")
        XCTAssertFalse(row("rel-5970").exists, "a sixth tag is listed before Show more")
        // `.buttonStyle(.link)` exposes the row as a Link, not a Button (measured).
        let more = sidebar.links["Show 995 more"]
        XCTAssertTrue(more.waitForExistence(timeout: 10), "no \"Show 995 more\" row under five tags")

        let window = app.windows.firstMatch
        let shot = window.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = dark ? "0634-sidebar-dark" : "0634-sidebar-light"
        attachment.lifetime = .keepAlways
        add(attachment)
        // The sidebar's own background, right of the Tags heading, follows
        // the appearance (semantic colours only).
        let strip = CGRect(x: tags.frame.maxX + 12, y: tags.frame.midY - 2, width: 30, height: 4)
        let luminance = meanLuminance(of: shot, window: window.frame, rect: strip)
        if dark {
            XCTAssertLessThan(luminance, 0.45, "the sidebar is light in Dark mode (luminance \(luminance))")
        } else {
            XCTAssertGreaterThan(luminance, 0.55, "the sidebar is dark in Light mode (luminance \(luminance))")
        }

        more.click()
        XCTAssertTrue(row("rel-5970").waitForExistence(timeout: 10),
                      "Show 995 more did not list the sixth tag")
        XCTAssertTrue(more.waitForNonExistence(timeout: 10), "Show 995 more is still shown")
    }
}

final class Spike0634SidebarLightUITests: Spike0634SidebarSupport {
    @MainActor
    func testTheSidebarInLight() { checkSidebar(dark: false) }
}

final class Spike0634SidebarDarkUITests: Spike0634SidebarSupport {
    @MainActor
    func testTheSidebarInDark() { checkSidebar(dark: true) }
}
