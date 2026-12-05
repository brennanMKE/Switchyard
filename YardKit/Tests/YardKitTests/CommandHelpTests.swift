// CommandHelpTests.swift — `switchyard <command> --help` is answered locally (#0708)

import Foundation
import Testing
@testable import YardKit

private actor HelpConnectCounter {
    private(set) var count = 0
    func increment() { count += 1 }
}

/// Runs `arguments` through `dispatch` with every connector replaced by one
/// that counts and throws, so a help request that reaches for the app — any
/// arm, launching or not — shows up as a non-zero count.
private func dispatchCountingConnects(
    _ arguments: [String]
) async -> (result: (stdout: String, stderr: String, exitCode: ExitCode), connects: Int) {
    let counter = HelpConnectCounter()
    let result = await dispatch(
        arguments: arguments,
        workingDirectory: "/",
        connect: { await counter.increment(); throw AppConnectionError.appUnavailable },
        connectHook: { await counter.increment(); throw AppConnectionError.appUnavailable },
        connectReview: { await counter.increment(); throw AppConnectionError.appUnavailable },
        connectAsk: { await counter.increment(); throw AppConnectionError.appUnavailable },
        connectResolve: { await counter.increment(); throw AppConnectionError.appUnavailable },
        connectWatch: { _ in await counter.increment(); throw AppConnectionError.appUnavailable },
        emitWatch: nil,
        environment: [:])
    return (result, await counter.count)
}

@Suite("#0708: <command> --help is answered locally")
struct CommandHelpTests {

    /// Every invocable spec: the registry minus the program itself.
    static let commandNames: [String] = CommandRegistry.all
        .filter { $0.name != CommandRegistry.switchyardSpec.name }
        .map(\.name)

    @Test func everyCommandIsCovered() {
        #expect(Self.commandNames.count == CommandRegistry.all.count - 1)
        #expect(Self.commandNames.contains("wt where"))
    }

    @Test("<command> --help and -h print that command's help, locally", arguments: commandNames)
    func commandHelpIsLocal(name: String) async throws {
        let spec = try #require(CommandRegistry.all.first { $0.name == name })
        let words = name.split(separator: " ").map(String.init)
        for form in ["--help", "-h"] {
            let arguments = words + [form]
            #expect(route(arguments) == .local, "\(arguments) must route locally")
            let direct = runYard(arguments: arguments)
            #expect(direct.stdout == renderHelp(for: spec), "\(arguments) printed: \(direct.stdout.prefix(80))")
            #expect(direct.stderr == "")
            #expect(direct.exitCode == .success)

            let (viaDispatch, connects) = await dispatchCountingConnects(arguments)
            #expect(connects == 0, "\(arguments) reached for the app")
            #expect(viaDispatch.stdout == direct.stdout)
            #expect(viaDispatch.exitCode == .success)
        }
    }

    @Test(
        "help anywhere after the command, nested groups included",
        arguments: [
            (["wt", "list", "--help"], "wt"),
            (["wt", "where", "-h"], "wt where"),
            (["stash", "push", "-h"], "stash"),
            (["stash", "push", "--message", "wip", "--help"], "stash"),
            (["branch", "create", "topic", "--help"], "branch"),
            (["commit", "--amend", "-h"], "commit"),
            (["status", "--json", "--help"], "status"),
            (["commit", "--message", "--help", "--help"], "commit"),
        ] as [([String], String)]
    )
    func helpAfterArguments(arguments: [String], specName: String) throws {
        let spec = try #require(CommandRegistry.all.first { $0.name == specName })
        #expect(route(arguments) == .local)
        let result = runYard(arguments: arguments)
        #expect(result.stdout == renderHelp(for: spec))
        #expect(result.exitCode == .success)
    }

    @Test func agentFlagBeforeTheCommandStillGetsHelp() async throws {
        let spec = try #require(CommandRegistry.all.first { $0.name == "status" })
        let (result, connects) = await dispatchCountingConnects(["--agent", "claude-code", "status", "--help"])
        #expect(connects == 0)
        #expect(result.stdout == renderHelp(for: spec))
        #expect(result.exitCode == .success)
    }

    /// Not help: `--help` as the value of a value-taking flag, or after the
    /// `--` separator (a path named `--help`). These still go to the app.
    @Test(
        "--help that is a value or a path is not help",
        arguments: [
            ["commit", "--message", "--help"],
            ["commit", "--message", "-h"],
            ["stash", "push", "--message", "--help"],
            ["stage", "--", "--help"],
            ["discard", "--", "-h"],
        ]
    )
    func valueOrPathIsNotHelp(arguments: [String]) {
        #expect(helpRequestSpec(arguments) == nil)
        #expect(route(arguments) == .remote)
    }

    @Test func helpValueReachesTheAppUnchanged() async {
        let (result, connects) = await dispatchCountingConnects(["commit", "--message", "--help"])
        #expect(connects == 1, "a commit whose message is --help is a commit, not help")
        #expect(result.exitCode == .appUnavailable)
    }

    @Test func unknownCommandWithHelpIsStillUnknown() {
        #expect(helpRequestSpec(["wehreami", "--help"]) == nil)
        #expect(route(["wehreami", "--help"]) == .unknown)
        #expect(runYard(arguments: ["wehreami", "--help"]).exitCode == .usage)
    }

    @Test func topLevelHelpPointsAtCommandHelp() {
        #expect(runYard(arguments: ["--help"]).stdout.contains("\n    switchyard <command> --help\t"))
    }

    @Test func hookArgvIsNeverHelp() {
        #expect(helpRequestSpec(["hook", "reference-transaction", "--help"]) == nil)
    }
}
