// 0793RestoreRepositoriesUITests.swift
//
// #0793: the repositories open when the app quits (⌘Q, the same graceful
// terminate Sparkle's install-and-relaunch uses) come back at the next
// launch -- including an ordinary launch that names no repository.

import XCTest

final class Spike0793RestoreRepositoriesUITests: XCTestCase {
    private let mapName = "uitest-map-repo"
    private let fixtureName = "uitest-fixture-repo"

    override func tearDown() {
        // Leave no saved layout behind for later spikes in this guest.
        let url = URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent(".local/state/switchyard/open-repositories.json")
        try? FileManager.default.removeItem(at: url)
        super.tearDown()
    }

    /// Whether the Window menu lists a window for the repository named `title`.
    @MainActor
    private func windowMenuLists(_ app: XCUIApplication, _ title: String) -> Bool {
        let menu = app.menuBars.menuBarItems["Window"]
        menu.click()
        // The Window menu titles a repository window "<name> (<branch>)"
        // (measured in the VM), so match the name and the space after it.
        let item = menu.menuItems.matching(NSPredicate(format: "title BEGINSWITH %@", title + " ")).firstMatch
        let found = item.waitFast(timeout: 10)
        app.typeKey(.escape, modifierFlags: [])
        return found
    }

    @MainActor
    private func quit(_ app: XCUIApplication) {
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 30), "⌘Q did not quit the app")
    }

    @MainActor
    func testOpenRepositoriesComeBackAfterQuit() {
        let app = XCUIApplication()
        // 1. Open the map fixture with persistence on, and quit.
        app.launchArguments = [
            "-uiTestRepository", UITestMapFixture.repositoryPath, "-uiTestRealSurfaces", "-uiTestPersistLayout",
        ]
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitFast(timeout: 60), "the app opened no window")
        XCTAssertTrue(windowMenuLists(app, mapName), "the map fixture is not open")
        quit(app)

        // 2. Open the other fixture: the map fixture comes back beside it.
        app.launchArguments = [
            "-uiTestRepository", UITestFixture.repositoryPath, "-uiTestRealSurfaces", "-uiTestPersistLayout",
        ]
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitFast(timeout: 60), "the app opened no window")
        XCTAssertTrue(windowMenuLists(app, fixtureName), "the launch repository is not open")
        XCTAssertTrue(windowMenuLists(app, mapName), "the map fixture was not reopened")
        quit(app)

        // 3. An ordinary launch, no repository named: both come back.
        app.launchArguments = ["-uiTestPersistLayout"]
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitFast(timeout: 60), "the app opened no window")
        XCTAssertTrue(windowMenuLists(app, mapName), "the map fixture was not reopened")
        XCTAssertTrue(windowMenuLists(app, fixtureName), "the other fixture was not reopened")
        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        shot.name = "0793-restored"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
