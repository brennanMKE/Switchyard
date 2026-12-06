import CoreGraphics
import XCTest

/// #0730: an agent's CLI changes to a repository no window shows open a
/// window for it -- without bringing the app forward -- and a read-only
/// command opens nothing. The fixture is scripts/uitest-fixtures/
/// make-unseen-fixture.sh (`git init` + two commits per repository, built in
/// the guest). Each class starts the app in a different state, puts Finder
/// in front, then drives the app's own embedded CLI. Assertions are on the
/// app's windows and its running state, never on git.
enum UnseenFixture {
    static let directory = "/Users/admin/uitest-unseen"
    static let shown = directory + "/shown"
    static func path(_ name: String) -> String { directory + "/" + name }
}

extension XCTestCase {
    /// The scenario every class shares, once the app is running with
    /// `agentRepository` in no window and Finder in front.
    @MainActor
    func assertCLIOpensAWindowInTheBackground(
        _ app: XCUIApplication, agentRepository name: String, screenshotPrefix: String
    ) throws {
        let repository = UnseenFixture.path(name)
        let cli = try Spike0731ExternalChangesUITests.embeddedCLI()

        // A read-only command opens nothing.
        let whereami = Self.run0730(cli, ["whereami"], in: repository)
        XCTAssertEqual(whereami.status, 0, "switchyard whereami failed: \(whereami.output)")
        let window = Self.windows(app, titled: name).firstMatch
        XCTAssertFalse(window.waitFast(timeout: 5),
                       "whereami opened a window for \(name); windows: \(Self.titles(app))")
        XCTAssertEqual(app.state, .runningBackground, "whereami brought the app forward")

        // A mutating command opens the repository, in the background.
        try "from the agent\n".write(toFile: repository + "/AGENT.txt", atomically: true, encoding: .utf8)
        let stage = Self.run0730(cli, ["stage", "AGENT.txt"], in: repository)
        XCTAssertEqual(stage.status, 0, "switchyard stage failed: \(stage.output)")
        let commit = Self.run0730(cli, ["commit", "--no-sign", "--message", "0730 agent commit \(name)"], in: repository)
        XCTAssertEqual(commit.status, 0, "switchyard commit failed: \(commit.output)")
        XCTAssertTrue(window.waitFast(timeout: 30),
                      "no window opened for \(name) after stage and commit; windows: \(Self.titles(app))")
        let row = window.staticTexts.matching(NSPredicate(
            format: "(label CONTAINS %@) OR (value CONTAINS %@)",
            "0730 agent commit \(name)", "0730 agent commit \(name)")).firstMatch
        XCTAssertTrue(row.waitFast(timeout: 30), "the window for \(name) does not show the agent's commit")
        XCTAssertEqual(app.state, .runningBackground,
                       "serving the CLI brought the app to the foreground (state \(app.state.rawValue))")
        // Visible: the frontmost ordinary window on screen is Switchyard's,
        // in front of the Finder window that was in front before.
        XCTAssertTrue(pollUntil(timeout: 10) { Self.frontmostWindowOwner() == "Switchyard" },
                      "the agent's window is not in front of other apps' windows; front to back: \(Self.windowOwners())")
        attach0730(XCUIScreen.main.screenshot(), named: "\(screenshotPrefix)-2-after-commit-screen")
        if window.exists {
            attach0730(window.screenshot(), named: "\(screenshotPrefix)-3-agent-window")
        }

        // A second command reuses the window: still exactly one.
        try "more from the agent\n".write(toFile: repository + "/AGENT2.txt", atomically: true, encoding: .utf8)
        let again = Self.run0730(cli, ["stage", "AGENT2.txt"], in: repository)
        XCTAssertEqual(again.status, 0, "the second switchyard stage failed: \(again.output)")
        XCTAssertTrue(window.waitFast(timeout: 10), "the window for \(name) went away")
        XCTAssertEqual(Self.windows(app, titled: name).count, 1,
                       "a later command opened a second window for \(name); windows: \(Self.titles(app))")
    }

    /// The app's windows for a repository folder. AppKit's accessibility
    /// title is "<title> – <subtitle>" once the branch is known (measured
    /// in the VM: "agent-b – main"), and just the title before.
    @MainActor
    static func windows(_ app: XCUIApplication, titled name: String) -> XCUIElementQuery {
        app.windows.matching(NSPredicate(format: "title == %@ OR title BEGINSWITH %@", name, name + " – "))
    }

    /// Owners of the on-screen ordinary (layer 0) windows, front to back.
    /// Owner names need no Screen Recording permission; window titles would.
    static func windowOwners() -> [String] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        return list.filter { ($0[kCGWindowLayer as String] as? Int) == 0 }
            .compactMap { $0[kCGWindowOwnerName as String] as? String }
    }

    static func frontmostWindowOwner() -> String? { windowOwners().first }

    /// Finder in front WITH a window, so a window Switchyard opens behind
    /// it is hidden -- the terminal in front of Brennan's screen.
    @MainActor
    func putFinderInFront(_ app: XCUIApplication) {
        _ = Self.run0730("/usr/bin/open", ["/Users/admin"], in: "/Users/admin")
        XCUIApplication(bundleIdentifier: "com.apple.finder").activate()
        XCTAssertTrue(pollUntil(timeout: 10) { Self.frontmostWindowOwner() == "Finder" },
                      "no Finder window in front; front to back: \(Self.windowOwners())")
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10),
                      "Switchyard is still frontmost after activating Finder")
    }

    @MainActor
    static func titles(_ app: XCUIApplication) -> [String] {
        app.windows.allElementsBoundByIndex.map(\.title)
    }

    static func run0730(_ tool: String, _ arguments: [String], in directory: String) -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.currentDirectoryURL = URL(fileURLWithPath: directory)
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do { try process.run() } catch { return (-1, "could not launch \(tool): \(error)") }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    @MainActor
    func attach0730(_ screenshot: XCUIScreenshot, named name: String) {
        let shot = XCTAttachment(screenshot: screenshot)
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}

/// Another repository's window is open and Finder is in front.
final class Spike0730OtherWindowUITests: XCTestCase {
    @MainActor
    func testCLIOpensASecondWindowInTheBackground() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UnseenFixture.shown, "-uiTestRealSurfaces"]
        app.launch()
        XCTAssertTrue(app.windows["shown"].waitFast(timeout: 60), "no window for the shown repository; windows: \(Self.titles(app))")
        putFinderInFront(app)
        attach0730(XCUIScreen.main.screenshot(), named: "0730-other-1-before-screen")
        try assertCLIOpensAWindowInTheBackground(app, agentRepository: "agent-a", screenshotPrefix: "0730-other")
    }
}

/// The app shows one empty window (an ordinary launch) and Finder is in front.
final class Spike0730EmptyWindowUITests: XCTestCase {
    @MainActor
    func testCLIFillsTheEmptyWindowInTheBackground() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitFast(timeout: 60), "the app opened no window")
        putFinderInFront(app)
        attach0730(XCUIScreen.main.screenshot(), named: "0730-empty-1-before-screen")
        try assertCLIOpensAWindowInTheBackground(app, agentRepository: "agent-b", screenshotPrefix: "0730-empty")
    }
}

/// The app is running with every window closed and Finder is in front.
final class Spike0730NoWindowUITests: XCTestCase {
    @MainActor
    func testCLIOpensAWindowWhenNoneIsOpen() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitFast(timeout: 60), "the app opened no window")
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(app.waitUntilDisappears(app.windows.firstMatch, timeout: 10),
                      "⌘W left a window open; windows: \(Self.titles(app))")
        putFinderInFront(app)
        attach0730(XCUIScreen.main.screenshot(), named: "0730-none-1-before-screen")
        try assertCLIOpensAWindowInTheBackground(app, agentRepository: "agent-c", screenshotPrefix: "0730-none")
    }
}
