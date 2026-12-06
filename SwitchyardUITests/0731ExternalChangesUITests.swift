import XCTest

/// #0731: a repository window that stays frontmost shows changes made
/// outside it -- first by the embedded `switchyard` CLI the app serves, then
/// by plain `git` -- with no click, no activation and no reopen. The fixture
/// is `git init` plus two scripted commits, generated in the guest by
/// scripts/run-ui-tests-vm.sh (`GUEST_EXTERNAL_FIXTURE`). Every assertion is
/// on the window; git is only the actor.
final class Spike0731ExternalChangesUITests: XCTestCase {
    static let repositoryPath = "/Users/admin/uitest-external-repo"
    static let secondSubject = "0731 second commit"
    static let cliSubject = "Visible from CLI"
    static let gitSubject = "Visible from git"

    @MainActor
    func testCommitsFromTheCLIAndFromGitAppearInTheOpenWindow() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", Self.repositoryPath, "-uiTestRealSurfaces"]
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitFast(timeout: 60), "the app opened no window")
        XCTAssertTrue(
            app.historyRows(containing: Self.secondSubject).firstMatch.waitFast(timeout: 30),
            "the fixture's second commit is not shown at launch")
        XCTAssertFalse(app.historyRows(containing: Self.cliSubject).firstMatch.exists)
        attachScreenshot(app, named: "0731-1-before")

        // The agent's turn: create a file, stage it and commit it through
        // the CLI embedded in the app under test. The app stays frontmost.
        try "hello from the CLI\n".write(
            toFile: Self.repositoryPath + "/HELLO.txt", atomically: true, encoding: .utf8)
        let cli = try Self.embeddedCLI()
        let stage = Self.run(cli, ["stage", "HELLO.txt"])
        XCTAssertEqual(stage.status, 0, "switchyard stage failed: \(stage.output)")
        let commit = Self.run(cli, ["commit", "--no-sign", "--message", Self.cliSubject])
        XCTAssertEqual(commit.status, 0, "switchyard commit failed: \(commit.output)")
        XCTAssertEqual(app.state, .runningForeground, "the app left the foreground")

        XCTAssertTrue(
            app.historyRows(containing: Self.cliSubject).firstMatch.waitFast(timeout: 30),
            "the commit the CLI made never appeared in the open window")
        // Proved above, with no click. Now select it so the screenshot shows
        // its subject in the Detail pane, readable by a person.
        app.selectHistoryRow(subject: Self.cliSubject)
        attachScreenshot(app, named: "0731-2-after-cli")

        // A human's turn in a terminal: plain git, nothing the app serves.
        let git = Self.run("/usr/bin/git", ["commit", "--allow-empty", "--no-gpg-sign", "-m", Self.gitSubject])
        XCTAssertEqual(git.status, 0, "git commit failed: \(git.output)")
        XCTAssertTrue(
            app.historyRows(containing: Self.gitSubject).firstMatch.waitFast(timeout: 30),
            "the commit plain git made never appeared in the open window")
        app.selectHistoryRow(subject: Self.gitSubject)
        attachScreenshot(app, named: "0731-3-after-git")
    }

    /// `Switchyard.app/Contents/Resources/bin/switchyard` beside this test
    /// runner in the build products directory -- the app under test's own
    /// CLI, not anything installed.
    static func embeddedCLI() throws -> String {
        var url = Bundle(for: Self.self).bundleURL
        while !url.lastPathComponent.hasSuffix("-Runner.app"), url.pathComponents.count > 1 {
            url.deleteLastPathComponent()
        }
        let cli = url.deletingLastPathComponent()
            .appendingPathComponent("Switchyard.app/Contents/Resources/bin/switchyard").path
        guard FileManager.default.isExecutableFile(atPath: cli) else {
            throw NSError(domain: "Spike0731", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "no embedded CLI at \(cli)"])
        }
        return cli
    }

    /// Runs a tool in the fixture and returns its exit status and combined
    /// output (for the failure message).
    static func run(_ tool: String, _ arguments: [String]) -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.currentDirectoryURL = URL(fileURLWithPath: repositoryPath)
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            return (-1, "could not launch \(tool): \(error)")
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    @MainActor
    private func attachScreenshot(_ app: XCUIApplication, named name: String) {
        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
