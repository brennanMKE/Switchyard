// NotARepositoryExitTests.swift — every repository command exits 6 outside a repository (#0717)

import Foundation
import Testing
import YardKit
@testable import YardCommands

/// The skill's "Before you start" promises "Outside a repository, commands
/// exit 6." Every repository command — every `CommandRegistry.all` name
/// with a row in `GlobalJSONFlagTests.composedArgv`, which already holds one
/// valid argv per command — run in a directory that is not a repository
/// exits 6 with `repository_error`, and its spec documents code 6.
///
/// Out of the sweep: `noop` and `skill`, which need no repository, and the
/// four dispatch-only arms (`review`, `ask`, `resolve`, `watch`), which the
/// app's request servers answer and `GlobalJSONFlagTests.dispatchArgv` covers.
@Suite("#0717: outside a repository, every repository command exits 6")
struct NotARepositoryExitTests {

    static let notRepositoryCommands: Set<String> = ["noop", "skill"]

    static let repositoryCommands: [String] =
        GlobalJSONFlagTests.composedArgv.keys
            .filter { !notRepositoryCommands.contains($0) }
            .sorted()

    @Test func theSweepCoversTheRegistrysRepositoryCommands() {
        #expect(Self.repositoryCommands.count == 37,
                "a registry command added or dropped changes this count: \(Self.repositoryCommands)")
    }

    @Test(arguments: repositoryCommands)
    func exitsSixWithRepositoryError(command: String) throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("yard-not-a-repo-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let argv = try #require(GlobalJSONFlagTests.composedArgv[command])

        // The composition the app runs: the engine arm first, `runYard` after.
        let reply = runEngineCommand(arguments: argv, workingDirectory: directory.path)
            ?? runYard(arguments: argv)

        #expect(reply.exitCode == .repositoryError, "\(argv): \(reply.stdout)")
        #expect(reply.stdout.contains(#""code":"repository_error""#), "\(argv): \(reply.stdout)")
        #expect(reply.stdout.contains("not a git repository"), "\(argv): \(reply.stdout)")
    }

    @Test(arguments: repositoryCommands)
    func theSpecDocumentsExitSix(command: String) throws {
        let spec = try #require(CommandRegistry.lookup(name: command))
        #expect(spec.exitCodes.contains { $0.code == 6 },
                "\(command)'s exit-code table must document 6; got \(spec.exitCodes.map(\.code))")
    }
}
