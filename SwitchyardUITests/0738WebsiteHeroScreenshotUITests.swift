// 0738WebsiteHeroScreenshotUITests.swift
//
// #0738: the website homepage's hero screenshots. One launch on the
// "Lighthouse" repository scripts/uitest-fixtures/make-hero-fixture.sh
// writes in the guest, the window dragged to a hero size, and a few window
// screenshots kept as `hero-<variant>` attachments, Light and Dark.
// scripts/website-hero-vm.sh runs it on a 1920x1200 pt guest display (the
// golden's 1024x768 cannot hold a 1440x900 window) and exports the PNGs.
// Never part of the regular run: the runner selects it only for `hero`.
//
// Like the tour, it keeps going when a step fails (`continueAfterFailure`):
// a picture of the wrong state is more useful here than no picture.

import XCTest

/// The repository make-hero-fixture.sh writes — keep the two in sync.
enum HeroFixture {
    static let repositoryPath = "/Users/admin/uitest-hero/Lighthouse"
    static let headSubject = "Pause polling while the Mac is asleep"
    static let mergeSubject = "Merge branch 'feature/notifications'"
    static let chartTip = "Show the sample time when hovering the chart"
    static let staged = "Sources/Lighthouse/BeaconStore.swift"
    static let unstaged = "README.md"
    /// The hero window, in points.
    static let windowSize = CGSize(width: 1440, height: 900)
    /// The sidebar wide enough for the branch names, and the
    /// Detail pane wide enough for a diff, so the map gets the middle.
    static let sidebarWidth: CGFloat = 300
    static let detailWidth: CGFloat = 620
}

class Spike0738WebsiteHeroSupport: XCTestCase {
    /// A map row by subject: its combined label is "subject, commit <oid>,
    /// by <author>…" (UITestSupport's `historyRows`, without its fixed author).
    @MainActor
    func row(_ app: XCUIApplication, _ subject: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(
            format: "(label CONTAINS %@ AND label CONTAINS ', commit ') OR " +
                "(value CONTAINS %@ AND value CONTAINS ', commit ')",
            subject, subject)).firstMatch
    }

    /// Keeps `window`'s screenshot as `hero-<name>`, with the banner gone and
    /// the pointer parked where it raises no hover state or tooltip.
    @MainActor
    func capture(_ name: String, _ app: XCUIApplication, _ window: XCUIElement) {
        app.dismissBackgroundActivityBanner()
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.985)).hover()
        usleep(1_500_000)
        let shot = XCTAttachment(screenshot: window.screenshot())
        shot.name = "hero-\(name)"
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Drags the bottom-right corner until the window is `size` (#0574's route).
    @MainActor
    func resize(_ window: XCUIElement, to size: CGSize) {
        for _ in 1...2 {
            let frame = window.frame
            if abs(frame.width - size.width) < 1, abs(frame.height - size.height) < 1 { return }
            let corner = window.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: frame.width - 3, dy: frame.height - 3))
            corner.press(forDuration: 0.6, thenDragTo: corner.withOffset(
                CGVector(dx: size.width - frame.width, dy: size.height - frame.height)))
            usleep(800_000)
        }
    }

    /// Drags the split-view divider at window x `from` (screen points) to `to`.
    @MainActor
    func dragDivider(_ window: XCUIElement, at from: CGFloat, to: CGFloat) {
        let origin = window.coordinate(withNormalizedOffset: .zero)
        let start = origin.withOffset(CGVector(dx: from - window.frame.minX, dy: window.frame.height / 2))
        start.press(forDuration: 0.6, thenDragTo: start.withOffset(CGVector(dx: to - from, dy: 0)))
        usleep(800_000)
    }

    /// Clicks a sidebar section header's disclosure triangle (the tour's route).
    @MainActor
    func toggleSidebarSection(_ app: XCUIApplication, _ title: String) {
        let sidebar = app.outlines.matching(
            NSPredicate(format: "label == 'Sidebar' OR identifier == 'Sidebar'")).firstMatch
        let header = sidebar.cells.containing(NSPredicate(format: "label == %@", title)).firstMatch
        let disclosure = header.disclosureTriangles.firstMatch
        guard disclosure.waitFast(timeout: 10) else {
            XCTFail("the sidebar's \(title) section has no disclosure control")
            return
        }
        header.hover()
        disclosure.tap()
    }

    @MainActor
    func runHero(dark: Bool) {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", HeroFixture.repositoryPath, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitFast(timeout: 60), "the app opened no window")
        XCTAssertTrue(row(app, HeroFixture.headSubject).waitFast(timeout: 60),
                      "the map never showed “\(HeroFixture.headSubject)”")

        resize(window, to: HeroFixture.windowSize)
        XCTAssertEqual(window.frame.width, HeroFixture.windowSize.width, accuracy: 1, "the window is not hero-wide")
        XCTAssertEqual(window.frame.height, HeroFixture.windowSize.height, accuracy: 1, "the window is not hero-tall")

        // The working changes, so the Detail pane holds the file lists.
        let workingRow = app.buttons["working-changes-row"]
        if workingRow.waitFast(timeout: 30) { workingRow.click() }

        // Open every "⋯ N" fold, so the whole history is on the map.
        let folds = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Folded '"))
        for _ in 1...4 where folds.firstMatch.exists {
            folds.firstMatch.click()
            usleep(800_000)
        }
        XCTAssertFalse(folds.firstMatch.exists, "a fold is still closed")
        if workingRow.exists { workingRow.click() }

        // The sidebar to its minimum, the Detail pane to a readable width.
        let sidebar = app.outlines.matching(
            NSPredicate(format: "label == 'Sidebar' OR identifier == 'Sidebar'")).firstMatch
        if sidebar.waitFast(timeout: 10) {
            dragDivider(window, at: sidebar.frame.maxX, to: window.frame.minX + HeroFixture.sidebarWidth)
        }
        let fileList = window.descendants(matching: .any)["changes-file-list"]
        if fileList.waitFast(timeout: 10) {
            dragDivider(window, at: fileList.frame.minX - 1,
                        to: window.frame.maxX - HeroFixture.detailWidth)
        }
        toggleSidebarSection(app, "Tags")

        let screen = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screen.name = "hero-screen"
        screen.lifetime = .keepAlways
        add(screen)

        // a: the staged BeaconStore.swift.
        let staged = app.changesRow(HeroFixture.staged, staged: true)
        if staged.waitFast(timeout: 30) {
            staged.click()
            XCTAssertTrue(app.text(containing: "darkBeacons").waitFast(timeout: 30),
                          "the staged diff did not show")
        } else {
            XCTFail("no staged \(HeroFixture.staged) row")
        }
        capture("a-working-staged", app, window)

        // b: the unstaged README's diff.
        let unstaged = app.changesRow(HeroFixture.unstaged, staged: false)
        if unstaged.waitFast(timeout: 30) {
            unstaged.click()
            XCTAssertTrue(app.text(containing: "Lighthouse posts a notification").waitFast(timeout: 30),
                          "the README diff did not show")
        } else {
            XCTFail("no unstaged \(HeroFixture.unstaged) row")
        }
        capture("b-working-unstaged", app, window)

        // c: the merge commit; d: the in-progress branch's tip.
        for (name, subject) in [("c-merge", HeroFixture.mergeSubject), ("d-chart-tip", HeroFixture.chartTip)] {
            let target = row(app, subject)
            if target.waitFast(timeout: 30) {
                target.tap()
                XCTAssertTrue(app.staticTexts["map-bubble-subject"].waitFast(timeout: 10),
                              "selecting “\(subject)” showed no bubble")
            } else {
                XCTFail("no map row for “\(subject)”")
            }
            capture(name, app, window)
        }
    }
}

final class Spike0738WebsiteHeroLightUITests: Spike0738WebsiteHeroSupport {
    @MainActor
    func testTheHeroInLight() { runHero(dark: false) }
}

final class Spike0738WebsiteHeroDarkUITests: Spike0738WebsiteHeroSupport {
    @MainActor
    func testTheHeroInDark() { runHero(dark: true) }
}
