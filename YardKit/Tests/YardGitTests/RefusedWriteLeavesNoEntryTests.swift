// RefusedWriteLeavesNoEntryTests.swift — a write that fails without changing anything is not a step (#0704)

import Foundation
import Testing
@testable import YardGit

struct RefusedWriteLeavesNoEntryTests {

    private let git = GitProcess()

    private func entryCount(_ repo: FixtureRepository) throws -> Int {
        try JournalAnchor.list(in: WorktreeContext.resolve(path: repo.url.path)).count
    }

    private func porcelain(_ repo: FixtureRepository) throws -> String {
        try git.run(["status", "--porcelain"], workingDirectory: repo.url.path).text
    }

    /// `switchyard commit --message "nothing staged"`: git exits 1 and
    /// nothing changes, so the journal must not grow.
    @Test func aCommitWithNothingStagedLeavesNoEntry() throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        let before = try entryCount(repo)

        #expect(throws: GitProcess.Failure.self) {
            try commitStaged(message: "nothing staged", at: repo.url.path)
        }

        #expect(try entryCount(repo) == before)
    }

    /// `switchyard stage nosuchfile`: git's pathspec refusal stages nothing.
    @Test func stagingAPathThatDoesNotExistLeavesNoEntry() throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        let before = try entryCount(repo)

        #expect(throws: GitProcess.Failure.self) {
            try stagePaths(["nosuchfile"], at: repo.url.path)
        }

        #expect(try entryCount(repo) == before)
    }

    /// The user-visible half: after a refused commit, undo reverses the
    /// stage that came before it, not the commit that never happened.
    @Test func undoAfterARefusedCommitUndoesTheLastSuccessfulOperation() throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        try Data("changed\n".utf8).write(to: repo.url.appendingPathComponent("a.txt"))
        try stagePaths(["a.txt"], at: repo.url.path)
        #expect(try porcelain(repo) == "M  a.txt\n")
        // An empty message: git aborts the commit, exit 1, nothing changes.
        #expect(throws: GitProcess.Failure.self) {
            try commitStaged(message: "", at: repo.url.path)
        }

        let reports = try JournalUndo.undo(in: WorktreeContext.resolve(path: repo.url.path))

        #expect(reports.map(\.entry.id).count == 1)
        #expect(try porcelain(repo) == " M a.txt\n",
                "the undo must unstage a.txt — the last operation that happened")
    }

    /// A body that changed something before it threw keeps its entry: that
    /// entry is what undoes the change.
    @Test func aFailedOperationThatChangedSomethingKeepsItsEntry() throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        let before = try entryCount(repo)
        struct Refused: Error {}

        #expect(throws: Refused.self) {
            try JournalCheckpoint.around(operation: "test", at: repo.url.path) { _ in
                try Data("written before failing\n".utf8)
                    .write(to: repo.url.appendingPathComponent("a.txt"))
                throw Refused()
            }
        }

        #expect(try entryCount(repo) == before + 1)
    }
}
