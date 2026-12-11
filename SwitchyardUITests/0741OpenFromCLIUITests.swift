import XCTest

/// #0741: `switchyard .` in a repository directory opens its window AND
/// brings the app to the front -- unlike #0730's background window for an
/// agent's writing command -- and a second `open` focuses the same window.
/// A plain folder opens nothing. Reuses #0730's fixture
/// (scripts/uitest-fixtures/make-unseen-fixture.sh, `git init` + scripted
/// commits) and helpers; Finder is in front, as a terminal would be.
final class Spike0741OpenFromCLIUITests: XCTestCase {
    @MainActor
    func testSwitchyardDotOpensAndActivates() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UnseenFixture.shown, "-uiTestRealSurfaces"]
        app.launch()
        XCTAssertTrue(app.windows["shown"].waitFast(timeout: 60), "no window for the shown repository; windows: \(Self.titles(app))")
        putFinderInFront(app)
        let cli = try Spike0731ExternalChangesUITests.embeddedCLI()

        // A plain folder: exit 6, nothing opens, the app stays behind.
        let plain = Self.run0730(cli, ["."], in: "/Users/admin")
        XCTAssertEqual(plain.status, 6, "switchyard . in a plain folder: \(plain.output)")
        XCTAssertTrue(plain.output.contains("repository_error"), plain.output)
        XCTAssertEqual(app.state, .runningBackground, "a refused open brought the app forward")

        // `switchyard .` in the repository: opened, in front, app active.
        let name = "agent-a"
        let repository = UnseenFixture.path(name)
        let opened = Self.run0730(cli, ["."], in: repository)
        XCTAssertEqual(opened.status, 0, "switchyard . failed: \(opened.output)")
        XCTAssertTrue(opened.output.contains(#""window":"opened""#), opened.output)
        XCTAssertTrue(opened.output.hasSuffix("}\n"), "no trailing newline: \(opened.output.debugDescription)")
        let window = Self.windows(app, titled: name).firstMatch
        XCTAssertTrue(window.waitFast(timeout: 30), "no window for \(name); windows: \(Self.titles(app))")
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10),
                      "switchyard . did not activate the app (state \(app.state.rawValue))")
        XCTAssertTrue(pollUntil(timeout: 10) { Self.frontmostWindowOwner() == "Switchyard" },
                      "the window is not in front; front to back: \(Self.windowOwners())")
        attach0730(XCUIScreen.main.screenshot(), named: "0741-1-after-open-screen")

        // Finder in front again; `open .` focuses the same window.
        putFinderInFront(app)
        let focused = Self.run0730(cli, ["open", "."], in: repository)
        XCTAssertEqual(focused.status, 0, "switchyard open . failed: \(focused.output)")
        XCTAssertTrue(focused.output.contains(#""window":"focused""#), focused.output)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10), "open . did not activate the app")
        XCTAssertEqual(Self.windows(app, titled: name).count, 1,
                       "a second open made a second window; windows: \(Self.titles(app))")
        attach0730(XCUIScreen.main.screenshot(), named: "0741-2-after-focus-screen")
    }
}
