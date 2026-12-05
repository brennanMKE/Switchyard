// RestoreChangedPathsOnlyTests.swift — restore writes only what differs, and never smudges (#0703)
//
// The fixture stands in for a git-lfs repository whose objects are not all
// present: a required smudge filter that exits 1 (`false`) on `big.bin`.
// No network, no git-lfs — the failure git reports is the same class
// (measured, git 2.54.0: `fatal: big.bin: smudge filter fail failed`, exit
// 128, with `big.bin` left deleted by the old `checkout-index -a -f`).

import Foundation
import Testing
@testable import YardGit

struct RestoreChangedPathsOnlyTests {

    private let git = GitProcess()

    /// `README.md` plus `big.bin`, which carries `filter=fail`. The clean
    /// half is `cat`, so committing works; the smudge half is `cat` too
    /// until `breakSmudge` makes it `false`.
    private func filteredRepository() throws -> FixtureRepository {
        var repo = try FixtureRepository()
        for (key, value) in [("filter.fail.clean", "cat"),
                             ("filter.fail.smudge", "cat"),
                             ("filter.fail.required", "true")] {
            try git.run(["config", key, value], workingDirectory: repo.url.path)
        }
        try repo.build([FixtureRepository.Commit("base", files: [
            ".gitattributes": "big.bin filter=fail\n",
            "README.md": "readme\n",
            "big.bin": "pointer\n",
        ])])
        return repo
    }

    /// Every later checkout of `big.bin` through git fails, as an LFS
    /// smudge does for an object that was never fetched.
    private func breakSmudge(in repo: FixtureRepository) throws {
        try git.run(["config", "filter.fail.smudge", "false"], workingDirectory: repo.url.path)
    }

    private func porcelain(_ repo: FixtureRepository) throws -> String {
        try git.run(["status", "--porcelain"], workingDirectory: repo.url.path).text
    }

    private func bytes(_ name: String, in repo: FixtureRepository) throws -> Data {
        try Data(contentsOf: repo.url.appendingPathComponent(name))
    }

    /// The issue's reproduction: `stage README.md`, then undo. The undo of
    /// a stage changes the index only, so no worktree file is written and
    /// the broken smudge is never reached.
    @Test func undoOfAStageNeverSmudgesAnUntouchedFile() throws {
        let repo = try filteredRepository()
        defer { repo.destroy() }
        try breakSmudge(in: repo)
        try Data("readme\nx\n".utf8).write(to: repo.url.appendingPathComponent("README.md"))
        try stagePaths(["README.md"], at: repo.url.path)
        #expect(try porcelain(repo) == "M  README.md\n")

        try JournalUndo.undo(in: WorktreeContext.resolve(path: repo.url.path))

        #expect(try porcelain(repo) == " M README.md\n",
                "the undo must unstage README.md and leave every other file alone")
        #expect(try bytes("big.bin", in: repo) == Data("pointer\n".utf8))
    }

    /// An undo that does rewrite the filtered file: the discard took
    /// `big.bin` back to its committed bytes, so undoing it must write the
    /// modified bytes back — from the raw snapshot, with no smudge run.
    @Test func undoWritesAFilteredFilesRawBytesWithoutSmudging() throws {
        let repo = try filteredRepository()
        defer { repo.destroy() }
        try Data("modified\n".utf8).write(to: repo.url.appendingPathComponent("big.bin"))
        try DiscardChanges.discardPaths(["big.bin"], at: repo.url.path)
        #expect(try bytes("big.bin", in: repo) == Data("pointer\n".utf8))
        try breakSmudge(in: repo)

        try JournalUndo.undo(in: WorktreeContext.resolve(path: repo.url.path))

        #expect(try bytes("big.bin", in: repo) == Data("modified\n".utf8))
        #expect(try porcelain(repo) == " M big.bin\n")
    }

    /// Only the paths whose bytes differ are staged for writing; a path
    /// created since is deleted; everything else is left alone.
    @Test func preparingARestoreNamesOnlyTheChangedPaths() throws {
        let repo = try filteredRepository()
        defer { repo.destroy() }
        let context = try WorktreeContext.resolve(path: repo.url.path)
        let snapshot = try WorktreeSnapshot.capture(in: context)
        try Data("edited\n".utf8).write(to: repo.url.appendingPathComponent("README.md"))
        try repo.writeUntracked(["new.txt": "new\n"])

        let prepared = try snapshot.prepareRestore(
            over: WorktreeSnapshot.capture(in: context), in: context)
        defer { prepared.discard() }

        #expect(prepared.writtenPaths == ["README.md"])
        #expect(prepared.deletedPaths == ["new.txt"])
        #expect(try bytes("README.md", in: repo) == Data("edited\n".utf8),
                "preparing must not touch the worktree")
    }

    /// A snapshot from before #0473 still goes through the smudge filter,
    /// and when that fails the worktree is exactly as it was: the failure
    /// happens while staging, before any file is removed or replaced.
    @Test func aRestoreWhoseSmudgeFailsLeavesTheWorktreeAsItWas() throws {
        let repo = try filteredRepository()
        defer { repo.destroy() }
        let context = try WorktreeContext.resolve(path: repo.url.path)
        // A legacy capture — no raw trailer — whose big.bin and README.md
        // both differ from the worktree below.
        let blob = try #require(try git.run(
            ["hash-object", "-w", "--stdin"], workingDirectory: repo.url.path,
            standardInput: Data("older\n".utf8)).lines.first)
        let tree = try #require(try git.run(
            ["mktree"], workingDirectory: repo.url.path,
            standardInput: Data("""
                100644 blob \(try git.run(["rev-parse", "HEAD:.gitattributes"], workingDirectory: repo.url.path).text.trimmingCharacters(in: .whitespacesAndNewlines))\t.gitattributes
                100644 blob \(blob)\tREADME.md
                100644 blob \(blob)\tbig.bin

                """.utf8)).lines.first)
        let legacy = try #require(try git.run(
            ["commit-tree", tree, "-m", "switchyard worktree snapshot"],
            workingDirectory: repo.url.path,
            extraEnvironment: WorktreeSnapshot.commitEnvironment).lines.first)
        let emptyTree = try #require(try git.run(
            ["hash-object", "-t", "tree", "/dev/null"], workingDirectory: repo.url.path).lines.first)
        try Data("readme\nx\n".utf8).write(to: repo.url.appendingPathComponent("README.md"))
        try breakSmudge(in: repo)

        #expect(throws: GitProcess.Failure.self) {
            try WorktreeSnapshot(commit: legacy, untrackedTree: emptyTree).restore(in: context)
        }

        #expect(try bytes("big.bin", in: repo) == Data("pointer\n".utf8),
                "a failed restore must not delete the file it could not write")
        #expect(try bytes("README.md", in: repo) == Data("readme\nx\n".utf8),
                "a failed restore must not write any other file either")
        #expect(try porcelain(repo) == " M README.md\n")
    }
}
