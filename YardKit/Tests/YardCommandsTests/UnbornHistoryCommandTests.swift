// UnbornHistoryCommandTests.swift — log and graph on a repository with no commits (#0718)

import Foundation
import Testing
import YardGit
import YardKit
@testable import YardCommands

/// On an unborn branch `log` and `graph` exit 0 with `"result":[]` — the
/// empty history the app already shows — instead of passing git's
/// `bad revision 'HEAD'` through as a repository error.
@Suite("#0718: log and graph on an unborn branch")
struct UnbornHistoryCommandTests {

    private static func result(_ stdout: String) throws -> Any? {
        let object = try JSONSerialization.jsonObject(with: Data(stdout.utf8))
        let top = try #require(object as? [String: Any], "stdout must be a JSON object: \(stdout)")
        #expect(top["ok"] as? Bool == true, "stdout: \(stdout)")
        return top["result"]
    }

    @Test(arguments: FixtureRepository.RefFormat.supported())
    func logOnAnUnbornBranchIsAnEmptyList(format: FixtureRepository.RefFormat) throws {
        let repo = try FixtureRepository(refFormat: format)
        defer { repo.destroy() }

        let reply = try #require(runEngineCommand(arguments: ["log"], workingDirectory: repo.url.path))
        #expect(reply.exitCode == .success, "stdout: \(reply.stdout)")
        #expect(reply.stderr.isEmpty)
        let list = try #require(try Self.result(reply.stdout) as? [Any], "result must be an array")
        #expect(list.isEmpty)
        #expect(reply.stdout.contains(#""result":[]"#))
    }

    @Test(arguments: FixtureRepository.RefFormat.supported())
    func graphOnAnUnbornBranchIsAnEmptyList(format: FixtureRepository.RefFormat) throws {
        let repo = try FixtureRepository(refFormat: format)
        defer { repo.destroy() }

        for arguments in [["graph"], ["graph", "--limit", "5"]] {
            let reply = try #require(runEngineCommand(arguments: arguments, workingDirectory: repo.url.path))
            #expect(reply.exitCode == .success, "\(arguments): \(reply.stdout)")
            let list = try #require(try Self.result(reply.stdout) as? [Any], "result must be an array")
            #expect(list.isEmpty)
        }
    }

    /// Only the default range is HEAD's: a range the caller names on an
    /// unborn branch is still git's refusal, a repository error at exit 6.
    @Test func anExplicitRangeOnAnUnbornBranchStillFails() throws {
        let repo = try FixtureRepository()
        defer { repo.destroy() }

        let reply = try #require(runEngineCommand(arguments: ["log", "HEAD"], workingDirectory: repo.url.path))
        #expect(reply.exitCode == .repositoryError, "stdout: \(reply.stdout)")
    }

    @Test func headIsUnbornOnlyOnAFreshRepository() throws {
        let fresh = try FixtureRepository()
        defer { fresh.destroy() }
        let linear = try FixtureRepository.linear()
        defer { linear.destroy() }
        let plain = FileManager.default.temporaryDirectory
            .appendingPathComponent("yard-unborn-plain-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: plain, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: plain) }

        #expect(headIsUnborn(fresh.url.path))
        #expect(!headIsUnborn(linear.url.path))
        #expect(!headIsUnborn(plain.path), "outside a repository is not an unborn branch")
    }

    /// Outside a repository the arms keep their repository error: the unborn
    /// answer must not swallow it.
    @Test(arguments: [["log"], ["graph"]])
    func outsideARepositoryIsStillExitSix(arguments: [String]) throws {
        let plain = FileManager.default.temporaryDirectory
            .appendingPathComponent("yard-unborn-non-repo-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: plain, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: plain) }

        let reply = try #require(runEngineCommand(arguments: arguments, workingDirectory: plain.path))
        #expect(reply.exitCode == .repositoryError)
    }
}
