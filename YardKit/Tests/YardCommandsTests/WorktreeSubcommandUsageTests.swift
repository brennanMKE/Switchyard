// WorktreeSubcommandUsageTests.swift — `wt` with no or an unknown subcommand (#0709)

import Foundation
import Testing
import YardKit
@testable import YardCommands

/// `switchyard wt` and `switchyard wt bogus` are the `wt` arm's own usage
/// refusals: exit 1, `usage`, and a message that names `wt`'s subcommands —
/// never `runYard`'s "Unknown subcommand 'wt'", which says `wt` does not
/// exist. The refusal is argument-shaped, so it holds outside a repository.
@Suite("#0709: wt subcommand usage")
struct WorktreeSubcommandUsageTests {

    private static func run(_ arguments: [String]) throws -> (stdout: String, stderr: String, exitCode: ExitCode) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("yard-wt-usage-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        // The composition the app runs: the engine arm first, `runYard` after.
        return runEngineCommand(arguments: arguments, workingDirectory: directory.path)
            ?? runYard(arguments: arguments)
    }

    private static func errorObject(_ stdout: String) throws -> [String: Any] {
        let object = try JSONSerialization.jsonObject(with: Data(stdout.utf8))
        let top = try #require(object as? [String: Any], "stdout must be a JSON object: \(stdout)")
        #expect(top["ok"] as? Bool == false)
        return try #require(top["error"] as? [String: Any], "a failure carries an error object: \(stdout)")
    }

    @Test func bareWtSaysItRequiresASubcommand() throws {
        let result = try Self.run(["wt"])
        #expect(result.exitCode == .usage)
        let error = try Self.errorObject(result.stdout)
        #expect(error["code"] as? String == "usage")
        #expect(error["message"] as? String == "wt requires a subcommand, list or where; got none.")
        #expect(result.stderr.contains("[error] usage: wt requires a subcommand"))
    }

    @Test func anUnknownWtSubcommandIsNamed() throws {
        let result = try Self.run(["wt", "bogus"])
        #expect(result.exitCode == .usage)
        let error = try Self.errorObject(result.stdout)
        #expect(error["code"] as? String == "usage")
        #expect(error["message"] as? String == "Unknown wt subcommand 'bogus'; wt takes list or where.")
    }

    /// The trailing global `--json` is stripped before the arm reads the
    /// subcommand, so `wt --json` is the bare form, not an unknown `--json`.
    @Test func wtWithOnlyTheJSONFlagIsTheBareForm() throws {
        let result = try Self.run(["wt", "--json"])
        #expect(result.exitCode == .usage)
        let error = try Self.errorObject(result.stdout)
        #expect(error["message"] as? String == "wt requires a subcommand, list or where; got none.")
    }

    @Test(arguments: [["wt"], ["wt", "bogus"]])
    func neverSaysWtItselfIsUnknown(arguments: [String]) throws {
        let result = try Self.run(arguments)
        #expect(!result.stdout.contains("Unknown subcommand 'wt'"), "\(arguments): \(result.stdout)")
        #expect(!result.stderr.contains("Unknown subcommand 'wt'"))
    }
}
