// HunksCommitCommandTests.swift — `hunks --commit <rev>` lists the ids
// `split` accepts (#0716)

import Foundation
import Testing
import YardGit
import YardKit
@testable import YardCommands

private func jsonObject(_ text: String) throws -> [String: Any] {
    let object = try JSONSerialization.jsonObject(with: Data(text.utf8))
    return try #require(object as? [String: Any], "stdout must decode as a JSON object: \(text)")
}

/// `c1 → c2` where c2 changes two distant lines of f.txt — two hunks, so
/// the commit is splittable. Nothing is staged: the staged and unstaged
/// areas are both empty, so an id can only come from the commit's diff.
private func twoHunkFixture() throws -> (repo: FixtureRepository, c2: String) {
    var repo = try FixtureRepository()
    try repo.build([
        .init("c1", files: ["f.txt": "l1\nl2\nl3\nl4\nl5\nl6\nl7\nl8\nl9\nl10\nl11\nl12\nl13\nl14\n"]),
        .init("c2", files: ["f.txt": "l1\nl2\nT3\nl4\nl5\nl6\nl7\nl8\nl9\nl10\nl11\nT12\nl13\nl14\n"]),
    ])
    return (repo, try #require(repo.oids["c2"]))
}

@Suite("hunks --commit")
struct HunksCommitCommandTests {

    @Test func commitHunksListTheIdsSplitAccepts() throws {
        let (repo, c2) = try twoHunkFixture()
        defer { repo.destroy() }

        let listed = try #require(
            runEngineCommand(arguments: ["hunks", "--commit", "HEAD"],
                             workingDirectory: repo.url.path))
        #expect(listed.exitCode == .success)
        let diffs = try #require(try jsonObject(listed.stdout)["result"] as? [[String: Any]])
        #expect(diffs.count == 1, "c2 changed one file; got \(diffs.count)")
        let hunks = try #require(diffs.first?["hunks"] as? [[String: Any]])
        #expect(hunks.count == 2, "c2's two distant edits are two hunks; got \(hunks.count)")
        let first = try #require(hunks.first)
        #expect((first["body"] as? [String])?.contains("+T3") == true,
                "the first hunk is the line-3 edit")
        let id = try #require(first["id"] as? String)

        let split = try #require(
            runEngineCommand(arguments: ["split", "HEAD", id, "--first", "first half",
                                          "--second", "second half", "--no-sign"],
                             workingDirectory: repo.url.path))
        #expect(split.exitCode == .success, "split accepts the listed id; got \(split.stdout)")
        #expect(try repo.revParse("HEAD^{tree}") == repo.revParse("\(c2)^{tree}"),
                "the split's second half rebuilds c2's tree")
        #expect(try repo.revParse("HEAD~2") == repo.revParse("\(c2)^"),
                "the split replaced c2 with two commits on c2's parent")
    }

    @Test func aRevisionOtherThanHeadListsThatCommitsHunks() throws {
        var repo = try FixtureRepository()
        defer { repo.destroy() }
        try repo.build([
            .init("c1", files: ["f.txt": "l1\nl2\nl3\nl4\nl5\nl6\nl7\nl8\nl9\nl10\nl11\nl12\nl13\nl14\n"]),
            .init("c2", files: ["f.txt": "l1\nl2\nT3\nl4\nl5\nl6\nl7\nl8\nl9\nl10\nl11\nT12\nl13\nl14\n"]),
            .init("c3", files: ["g.txt": "only in c3\n"]),
        ])

        let listed = try #require(
            runEngineCommand(arguments: ["hunks", "--commit", "HEAD~1"],
                             workingDirectory: repo.url.path))
        #expect(listed.exitCode == .success)
        let diffs = try #require(try jsonObject(listed.stdout)["result"] as? [[String: Any]])
        #expect(diffs.count == 1, "HEAD~1 is c2, which changed one file; got \(diffs.count)")
        let hunks = try #require(diffs.first?["hunks"] as? [[String: Any]])
        #expect(hunks.count == 2, "c2's two distant edits, not c3's one; got \(hunks.count)")
        let bodies = hunks.compactMap { $0["body"] as? [String] }.flatMap { $0 }
        #expect(bodies.contains("+T3"), "lists c2's line-3 edit")
        #expect(!bodies.contains("+only in c3"), "does not list HEAD's (c3's) change")
    }

    @Test func anUnknownRevisionIsARequestFailureAtExitFour() throws {
        let (repo, _) = try twoHunkFixture()
        defer { repo.destroy() }

        let result = try #require(
            runEngineCommand(arguments: ["hunks", "--commit", "no-such-rev"],
                             workingDirectory: repo.url.path))
        #expect(result.exitCode == .requestFailed)
        let error = try #require(try jsonObject(result.stdout)["error"] as? [String: Any])
        #expect(error["code"] as? String == "request_failed")
        #expect((error["message"] as? String)?.contains("no-such-rev") == true)
    }

    @Test func aMissingOrDoubledCommitValueIsAUsageFailure() throws {
        let (repo, _) = try twoHunkFixture()
        defer { repo.destroy() }

        for arguments in [["hunks", "--commit"], ["hunks", "--commit", "HEAD", "--staged"],
                          ["hunks", "--commit", "--staged"]] {
            let result = try #require(
                runEngineCommand(arguments: arguments, workingDirectory: repo.url.path))
            #expect(result.exitCode == .usage, "\(arguments) is a usage failure")
        }
    }
}
