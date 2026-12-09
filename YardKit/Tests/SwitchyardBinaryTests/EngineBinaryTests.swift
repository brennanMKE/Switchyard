// EngineBinaryTests.swift — what the app answers, from the `yard-engine`
// binary (#0729).
//
// The app serves every command with `runEngineCommand(...) ?? runYard(...)`
// (Switchyard/AppXPCServer.swift). `yard-engine` runs that same composition
// in-process with no XPC, so the engine-answered contracts a caller sees —
// exit 6 outside a repository, one envelope per invocation, `wt`'s own usage
// error — are reachable as a subprocess without the app.

import Foundation
import Testing
import YardGit
@testable import YardKit

@Suite("yard-engine binary")
struct EngineBinaryTests {

    /// #0717: these exited 4 `request_failed` (or worse) outside a repository.
    @Test("outside a repository every repository command exits 6 with one repository_error envelope",
          arguments: [
            ["whereami"], ["status"], ["conflicts"], ["wt", "list"], ["wt", "where"], ["log"], ["graph"],
            ["rerere", "status"], ["tag", "x", "HEAD"], ["branch", "create", "x"], ["set-tip", "HEAD"],
            ["rewrite-diff", "abc"], ["absorb", "--dry-run"], ["stash", "list"],
            ["file-history", "a.txt"], ["blame", "a.txt"], ["remote", "list"], ["status", "--json"],
          ])
    func outsideRepository(argv: [String]) async throws {
        let result = try await withDirectory(.plainDirectory) { try await BinaryRunner.run(BinaryRunner.yardEngine, argv, in: $0) }
        #expect(result.exitCode == 6, "\(argv): \(result.stdout)")
        #expect(try result.failureCode() == "repository_error", "\(argv): \(result.stdout)")
    }

    /// #0709: these said "Unknown subcommand 'wt'".
    @Test("bare or unknown wt is wt's own usage error, exit 1",
          arguments: [(["wt"], "wt requires a subcommand"), (["wt", "bogus"], "Unknown wt subcommand 'bogus'")])
    func wtUsage(argv: [String], message: String) async throws {
        let result = try await withDirectory(.repository) { try await BinaryRunner.run(BinaryRunner.yardEngine, argv, in: $0) }
        #expect(result.exitCode == 1)
        let envelope = try result.oneEnvelope()
        let error = try #require(envelope["error"] as? [String: Any])
        #expect(error["code"] as? String == "usage")
        let text = try #require(error["message"] as? String)
        #expect(text.hasPrefix(message), "message: \(text)")
        #expect(!text.contains("Unknown subcommand 'wt'"))
    }

    /// #0714: absorb printed one envelope per hunk, then a summary.
    @Test("absorb --dry-run with two staged hunks prints exactly one envelope")
    func absorbOneEnvelope() async throws {
        var repo = try FixtureRepository()
        defer { repo.destroy() }
        try repo.build([FixtureRepository.Commit("a"), FixtureRepository.Commit("b")])
        try "a2\n".write(to: repo.url.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)
        try "b2\n".write(to: repo.url.appendingPathComponent("b.txt"), atomically: true, encoding: .utf8)
        try await GitProcess().run(["add", "a.txt", "b.txt"], workingDirectory: repo.url.path)

        let result = try await BinaryRunner.run(BinaryRunner.yardEngine, ["absorb", "--dry-run"], in: repo.url)
        #expect(result.exitCode == 0, "\(result.stdout)")
        let envelope = try result.oneEnvelope()
        #expect(envelope["ok"] as? Bool == true)
        let hunks = try #require((envelope["result"] as? [String: Any])?["hunks"] as? [[String: Any]])
        #expect(hunks.count == 2, "both staged hunks are in the one envelope: \(result.stdout)")
    }

    @Test("a read command in a repository prints one success envelope", arguments: [["whereami"], ["status"], ["log"], ["wt", "list"]])
    func readCommandsInRepository(argv: [String]) async throws {
        let result = try await withDirectory(.repository) { try await BinaryRunner.run(BinaryRunner.yardEngine, argv, in: $0) }
        #expect(result.exitCode == 0, "\(argv): \(result.stdout)")
        #expect(try result.oneEnvelope()["ok"] as? Bool == true)
    }
}
