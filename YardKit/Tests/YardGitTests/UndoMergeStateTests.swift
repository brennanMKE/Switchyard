// UndoMergeStateTests.swift — undoing a conflicted merge, revert or cherry-pick ends it (#0705)
//
// Measured before the fix, git 2.54.0: after `merge` stopped on conflicts
// and `undo` ran, `MERGE_HEAD`, `MERGE_MSG`, `MERGE_MODE` and `AUTO_MERGE`
// were still there and `whereAmI` read `isMidMerge` with no conflicts.

import Foundation
import Testing
@testable import YardGit

struct UndoMergeStateTests {

    private let git = GitProcess()
    private let hermetic = ["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_SYSTEM": "/dev/null"]

    /// `main` and `feature` both edit line 3 of `f.txt` from `c1`.
    private func conflictingRepository(_ format: FixtureRepository.RefFormat) throws -> FixtureRepository {
        var repo = try FixtureRepository(refFormat: format)
        try repo.build([
            .init("c1", files: ["f.txt": "l1\nl2\nl3\nl4\nl5\n"]),
            .init("c2", files: ["f.txt": "l1\nl2\nA3\nl4\nl5\n"]),
            .init("f1", parents: ["c1"], files: ["f.txt": "l1\nl2\nB3\nl4\nl5\n"]),
        ])
        try repo.branch("feature", at: "f1")
        try repo.checkout("main")
        return repo
    }

    /// The pseudo-ref's oid, or nil — `rev-parse` reads it in either ref
    /// format; under reftable `CHERRY_PICK_HEAD` is no file at all.
    private func pseudoRef(_ name: String, in repo: FixtureRepository) throws -> String? {
        let out = try git.capture(["rev-parse", "--verify", "--quiet", name],
                                  workingDirectory: repo.url.path)
        return out.exitCode == 0 ? out.lines.first : nil
    }

    private func gitFile(_ name: String, in repo: FixtureRepository) throws -> Data? {
        let path = try WorktreeContext.resolve(path: repo.url.path).path(for: name)
        return FileManager.default.contents(atPath: path)
    }

    private func porcelain(_ repo: FixtureRepository) throws -> String {
        try git.run(["status", "--porcelain"], workingDirectory: repo.url.path).text
    }

    private func undo(_ repo: FixtureRepository) throws -> [JournalRestore.Report] {
        try JournalUndo.undo(in: WorktreeContext.resolve(path: repo.url.path))
    }

    private func conflictedMerge(_ repo: FixtureRepository) throws {
        #expect(throws: MergeError.self) {
            _ = try Merge.run(branch: "feature", intent: .noFastForward,
                              at: repo.url.path, extraEnvironment: hermetic)
        }
    }

    /// The issue's reproduction: a conflicted merge, then undo.
    @Test(arguments: FixtureRepository.RefFormat.supported())
    func undoOfAConflictedMergeEndsTheMerge(format: FixtureRepository.RefFormat) throws {
        let repo = try conflictingRepository(format)
        defer { repo.destroy() }
        try conflictedMerge(repo)
        #expect(try gitFile("MERGE_HEAD", in: repo) != nil, "the merge stopped on conflicts")

        let reports = try undo(repo)

        for name in MergeStateSnapshot.fileNames {
            #expect(try gitFile(name, in: repo) == nil, "\(name) must be gone after the undo")
        }
        #expect(try pseudoRef("AUTO_MERGE", in: repo) == nil)
        #expect(try porcelain(repo) == "")
        let here = try whereAmI(path: repo.url.path)
        #expect(!here.isMidMerge)
        #expect(here.conflictCount == 0)
        #expect(reports.first?.restored.contains(.sequencer) == true,
                "clearing the merge is reported as restoring the sequencer piece")
    }

    /// Redo puts the merge back exactly: the pre-restore entry captured it.
    @Test(arguments: FixtureRepository.RefFormat.supported())
    func redoPutsTheConflictedMergeBack(format: FixtureRepository.RefFormat) throws {
        let repo = try conflictingRepository(format)
        defer { repo.destroy() }
        try conflictedMerge(repo)
        let mergeHead = try gitFile("MERGE_HEAD", in: repo)
        let mergeMessage = try gitFile("MERGE_MSG", in: repo)
        let autoMerge = try pseudoRef("AUTO_MERGE", in: repo)
        _ = try undo(repo)

        try JournalUndo.redo(in: WorktreeContext.resolve(path: repo.url.path))

        #expect(try gitFile("MERGE_HEAD", in: repo) == mergeHead)
        #expect(try gitFile("MERGE_MSG", in: repo) == mergeMessage)
        #expect(try pseudoRef("AUTO_MERGE", in: repo) == autoMerge)
        let here = try whereAmI(path: repo.url.path)
        #expect(here.isMidMerge)
        #expect(here.conflictCount == 1)
    }

    /// The same for a revert and a cherry-pick — asserted through
    /// `rev-parse`, because under reftable their pseudo-refs are no files.
    @Test(arguments: FixtureRepository.RefFormat.supported())
    func undoOfAConflictedRevertOrCherryPickEndsIt(format: FixtureRepository.RefFormat) throws {
        for (pseudo, replay) in [
            ("REVERT_HEAD", { (path: String) in
                _ = try Replay.revert(commit: "main~1", at: path, extraEnvironment: hermetic) }),
            ("CHERRY_PICK_HEAD", { (path: String) in
                _ = try Replay.cherryPick(commit: "feature", at: path, extraEnvironment: hermetic) }),
        ] as [(String, (String) throws -> Void)] {
            let repo = try conflictingRepository(format)
            defer { repo.destroy() }
            if pseudo == "REVERT_HEAD" {
                // Reverting c2 under a later edit of the same line conflicts.
                try Data("l1\nl2\nC3\nl4\nl5\n".utf8)
                    .write(to: repo.url.appendingPathComponent("f.txt"))
                try git.run(["commit", "-qam", "c3"], workingDirectory: repo.url.path,
                            extraEnvironment: hermetic)
            }
            #expect(throws: (any Error).self) { try replay(repo.url.path) }
            #expect(try pseudoRef(pseudo, in: repo) != nil, "\(pseudo) stopped on conflicts")

            _ = try undo(repo)

            #expect(try pseudoRef(pseudo, in: repo) == nil, "\(pseudo) must be gone")
            #expect(try pseudoRef("AUTO_MERGE", in: repo) == nil)
            #expect(try gitFile("MERGE_MSG", in: repo) == nil)
            #expect(try porcelain(repo) == "")
        }
    }

    /// A multi-pick replay — Rewrite's reorder — leaves git's `sequencer/`
    /// directory beside `CHERRY_PICK_HEAD`. Undo removes both; redo puts the
    /// directory back file for file.
    @Test(arguments: FixtureRepository.RefFormat.supported())
    func undoOfAConflictedReplayRemovesTheSequencerDirectoryAndRedoRestoresIt(
        format: FixtureRepository.RefFormat
    ) throws {
        var repo = try FixtureRepository(refFormat: format)
        defer { repo.destroy() }
        try repo.build([
            .init("c1", files: ["f.txt": "l1\nl2\nl3\nl4\n"]),
            .init("c2", files: ["f.txt": "l1\nl2\nT3\nl4\n"]),
            .init("c3", files: ["f.txt": "l1\nl2\nZ3\nl4\n"]),
        ])
        let c2 = try #require(repo.oids["c2"])
        let c3 = try #require(repo.oids["c3"])
        #expect(throws: RewriteError.self) {
            _ = try Rewrite.reorder(commit: c3, position: .before, reference: c2,
                                    at: repo.url.path, extraEnvironment: hermetic)
        }
        let context = try WorktreeContext.resolve(path: repo.url.path)
        let sequencer = try context.path(for: "sequencer")
        let before = try FileManager.default.contentsOfDirectory(atPath: sequencer).sorted()
        #expect(!before.isEmpty, "the stopped replay keeps a sequencer directory")

        _ = try undo(repo)

        #expect(!FileManager.default.fileExists(atPath: sequencer), "sequencer/ must be gone")
        #expect(try pseudoRef("CHERRY_PICK_HEAD", in: repo) == nil)
        #expect(try porcelain(repo) == "")

        try JournalUndo.redo(in: context)

        #expect(try FileManager.default.contentsOfDirectory(atPath: sequencer).sorted() == before)
        #expect(try pseudoRef("CHERRY_PICK_HEAD", in: repo) != nil)
    }

    /// An undo whose target was itself mid-merge keeps the merge: here the
    /// undo of a `stage` made while the merge was stopped. A restore that
    /// cleared the merge state unconditionally fails this.
    @Test func undoOfAStageDuringAMergeKeepsTheMerge() throws {
        let repo = try conflictingRepository(.files)
        defer { repo.destroy() }
        try conflictedMerge(repo)
        let mergeHead = try gitFile("MERGE_HEAD", in: repo)
        try Data("l1\nl2\nAB3\nl4\nl5\n".utf8).write(to: repo.url.appendingPathComponent("f.txt"))
        try stagePaths(["f.txt"], at: repo.url.path)

        _ = try undo(repo)

        #expect(try gitFile("MERGE_HEAD", in: repo) == mergeHead)
        let here = try whereAmI(path: repo.url.path)
        #expect(here.isMidMerge)
        #expect(here.conflictCount == 1, "the undo of the stage puts the conflict back")
    }
}
