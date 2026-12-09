// PreCheckRefusalCommandTests.swift — the pre-check refusals over an index an
// earlier operation left conflicted name that operation (#0725)

import Foundation
import Testing
import YardGit
import YardKit
@testable import YardCommands

/// Splits a newline-delimited payload into its JSON objects, failing loudly
/// when a line does not decode — Rule 7.
private func payloadLines(_ stdout: String) throws -> [[String: Any]] {
    var raw = stdout.split(separator: "\n", omittingEmptySubsequences: false)
    if raw.last == "" { raw = raw.dropLast() }
    #expect(!raw.isEmpty, "the payload must carry at least one JSON line")
    return try raw.map { line in
        let object = try JSONSerialization.jsonObject(with: Data(line.utf8))
        return try #require(object as? [String: Any],
                            "payload line must decode as a JSON object: \(line)")
    }
}

struct PreCheckRefusalCommandTests {

    /// #0725: each command refused because a conflicted merge already holds
    /// the index says so — whose conflicts, that nothing was touched — and
    /// never that its own operation stopped or was left in progress. Exit 8
    /// and `blocked_on_conflicts` are unchanged.
    @Test(arguments: [
        ["split", "HEAD", "0123456789ab"],
        ["absorb"],
        ["merge", "main", "--no-ff"],
        ["revert", "HEAD"],
        ["cherry-pick", "HEAD"],
    ])
    func aRefusalOverAnEarlierMergesConflictsSaysSo(arguments: [String]) throws {
        let repo = try FixtureRepository.conflicted()
        defer { repo.destroy() }
        let before = try repo.revParse("HEAD")

        let result = try #require(
            runEngineCommand(arguments: arguments, workingDirectory: repo.url.path))

        #expect(result.exitCode == .blockedOnConflicts, "still exit 8")
        let object = try #require(try payloadLines(result.stdout).first)
        let error = try #require(object["error"] as? [String: Any])
        #expect(error["code"] as? String == "blocked_on_conflicts")
        let message = try #require(error["message"] as? String)
        #expect(message.hasPrefix(
            "\(arguments[0]) refused: the index already holds conflicts in f.txt "
                + "from the merge in progress"), "\(message)")
        #expect(message.contains("nothing was touched; finish or abort the merge first"))
        #expect(!message.contains("left in progress"), "nothing of ours was started: \(message)")
        #expect(!message.contains("--continue"), "never advise continuing someone else's operation")
        #expect(try repo.revParse("HEAD") == before, "nothing was created or moved")
    }
}
