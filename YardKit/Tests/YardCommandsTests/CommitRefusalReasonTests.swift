// CommitRefusalReasonTests.swift — a refused commit carries git's reason (#0719)

import Foundation
import Testing
import YardGit
import YardKit
@testable import YardCommands

/// The failure envelope's `error.message`.
private func errorMessage(_ reply: EngineReply) throws -> String {
    let object = try envelope(reply)
    let error = try #require(object["error"] as? [String: Any], "no error in \(reply.stdout)")
    return try #require(error["message"] as? String)
}

/// When git refuses a commit, the message carries git's reason — stdout as
/// well as stderr, because git explains an empty index on stdout — and the
/// nothing-staged case says plainly that nothing is staged.
@Suite("#0719: commit errors carry git's reason")
struct CommitRefusalReasonTests {

    @Test func aCleanTreeSaysNothingIsStaged() throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }

        let reply = try runArm(["commit", "--message", "nothing staged"], in: repo.url.path)

        #expect(reply.exitCode == .repositoryError)
        let message = try errorMessage(reply)
        #expect(message.contains("nothing is staged to commit"), "message: \(message)")
        #expect(message.contains("nothing to commit, working tree clean"), "message: \(message)")
    }

    @Test func unstagedChangesOnlySayNothingIsStaged() throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        try write("a changed\n", to: "a.txt", in: repo)

        let reply = try runArm(["commit", "--message", "unstaged only"], in: repo.url.path)

        #expect(reply.exitCode == .repositoryError)
        let message = try errorMessage(reply)
        #expect(message.contains("nothing is staged to commit"), "message: \(message)")
        #expect(message.contains("no changes added to commit"), "message: \(message)")
        #expect(!message.contains("Changes not staged for commit"),
                "only git's summary line is quoted, not its status listing: \(message)")
    }

    @Test func untrackedFilesOnlySayNothingIsStaged() throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        try write("new\n", to: "new.txt", in: repo)

        let reply = try runArm(["commit", "--message", "untracked only"], in: repo.url.path)

        #expect(reply.exitCode == .repositoryError)
        let message = try errorMessage(reply)
        #expect(message.contains("nothing is staged to commit"), "message: \(message)")
        #expect(message.contains("nothing added to commit but untracked files present"), "message: \(message)")
        #expect(!message.contains("new.txt"), "the untracked listing is not quoted: \(message)")
    }

    /// A refusal that is not an empty index keeps git's stderr reason and
    /// never claims nothing is staged.
    @Test func anEmptyMessageKeepsGitsStderrReason() throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        try write("a changed\n", to: "a.txt", in: repo)
        try git(["add", "a.txt"], in: repo.url.path)

        let reply = try runArm(["commit", "--message", ""], in: repo.url.path)

        #expect(reply.exitCode == .repositoryError)
        let message = try errorMessage(reply)
        #expect(message.contains("Aborting commit due to empty commit message."), "message: \(message)")
        #expect(!message.contains("nothing is staged"))
    }
}
