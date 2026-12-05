// WhereAmIStagedCountTests.swift — a staged rename counts once in stagedCount (#0711)

import Foundation
import Testing
@testable import YardGit

struct WhereAmIStagedCountTests {

    private let git = GitProcess()

    /// The CLI test pass's shape: one staged rename (`git mv`) and one staged
    /// new file. `git status` shows two staged entries; `stagedCount` was 3,
    /// because plumbing `diff-index` never detects renames on its own.
    @Test(arguments: FixtureRepository.RefFormat.supported())
    func aStagedRenameCountsOnce(format: FixtureRepository.RefFormat) throws {
        let repo = try renameAndAddRepo(format)
        defer { repo.destroy() }
        let path = repo.url.path

        // The fixture must really hold a rename, or this pins nothing.
        let status = try gitStatus(at: path)
        let renamed = try #require(status.entries.first { $0.path == "b3.txt" })
        #expect(renamed.originalPath == "b.txt")

        #expect(try whereAmI(path: path, git: git).stagedCount == 2)
    }

    /// The async twin runs the same shared probe arguments.
    @Test func theAsyncWhereAmICountsAStagedRenameOnce() async throws {
        let repo = try renameAndAddRepo(.files)
        defer { repo.destroy() }
        let result: WhereAmI = try await whereAmI(path: repo.url.path, git: git)
        #expect(result.stagedCount == 2)
    }

    private func renameAndAddRepo(_ format: FixtureRepository.RefFormat) throws -> FixtureRepository {
        let repo = try FixtureRepository.linear(refFormat: format)
        let path = repo.url.path
        try git.run(["mv", "b.txt", "b3.txt"], workingDirectory: path)
        try repo.writeUntracked(["f2.txt": "new\n"])
        try git.run(["add", "f2.txt"], workingDirectory: path)
        return repo
    }

    /// `stagedCount` equals the number of `gitStatus` entries whose `staged`
    /// is not `.` — across a pure rename, a rename with an edit, an add, a
    /// modification, a deletion, and an intent-to-add file (`.A` in status:
    /// nothing staged, so it must not count).
    @Test func stagedCountMatchesStatusEntriesWithAStagedSide() throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        let path = repo.url.path

        try repo.writeUntracked(["long.txt": (1...20).map { "line \($0)\n" }.joined()])
        try git.run(["add", "long.txt"], workingDirectory: path)
        try git.run(["commit", "-q", "-m", "long"], workingDirectory: path)

        try git.run(["mv", "b.txt", "b3.txt"], workingDirectory: path)          // pure rename
        try git.run(["mv", "long.txt", "long2.txt"], workingDirectory: path)    // rename + edit
        try repo.writeUntracked([
            "long2.txt": (1...20).map { $0 == 7 ? "line 7 EDIT\n" : "line \($0)\n" }.joined(),
            "a.txt": "a changed\n",
            "f2.txt": "new\n",
            "ita.txt": "intent\n",
        ])
        try git.run(["add", "long2.txt", "a.txt", "f2.txt"], workingDirectory: path)
        try git.run(["rm", "-q", "c.txt"], workingDirectory: path)              // deletion
        try git.run(["add", "-N", "ita.txt"], workingDirectory: path)           // intent-to-add

        let status = try gitStatus(at: path)
        let stagedEntries = status.entries.filter { $0.staged != .unmodified }
        // a.txt, b3.txt (rename), c.txt (deleted), f2.txt, long2.txt (rename)
        #expect(stagedEntries.count == 5)

        #expect(try whereAmI(path: path, git: git).stagedCount == stagedEntries.count)
    }
}
