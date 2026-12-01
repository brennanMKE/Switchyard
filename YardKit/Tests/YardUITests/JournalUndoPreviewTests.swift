// JournalUndoPreviewTests.swift — #0624: "Undo X will…".
//
// The engine preview is tested against real fixtures through the public
// loader (`loadUndoPreview`), each case checked against what the undo then
// actually does; the words are pure values over hand-built previews.

import Foundation
import Testing
@testable import YardGit
import YardUI

@Suite("Undo preview, against the repository")
struct JournalUndoPreviewEngineTests {
    private func git(_ args: [String], _ path: String) throws -> String {
        try GitProcess().run(args, workingDirectory: path).lines.first ?? ""
    }

    private func rows(_ path: String) async throws -> [JournalUndoRow] {
        JournalUndoList.rows(in: try await loadJournalListing(at: path))
    }

    /// Undo Commit: main moves back to its parent, the commit leaves the
    /// branches, its file is staged again, nothing is refused, and origin
    /// (whose `origin/main` is not moved) is named as not affected.
    @Test func undoCommitMovesMainBackAndStagesItsFileAgain() async throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        let path = repo.url.path
        _ = try repo.addUpstream()
        let before = try repo.revParse("main")
        try repo.writeUntracked(["one.txt": "1\n"])
        try stagePaths(["one.txt"], at: path)
        _ = try commitStaged(message: "Add one", at: path)
        let after = try repo.revParse("main")

        let row = try #require(try await rows(path).first)
        let preview = try await loadUndoPreview(at: path, firstStep: row.id, finalStep: row.id)
        #expect(preview.refMoves == [JournalUndoPreview.RefMove(
            ref: "refs/heads/main", from: after, to: before, direction: .back)])
        #expect(preview.head == nil)
        #expect(preview.returning == [])
        #expect(preview.leaving == [JournalUndoPreview.Commit(oid: after, subject: "Add one")])
        #expect(preview.stagedNow == [])
        #expect(preview.stagedAfter == ["one.txt"])
        #expect(preview.unstagedNow == [] && preview.unstagedAfter == [])
        #expect(preview.laterChanges == [])
        #expect(preview.remotes == ["origin"])

        // And the undo does exactly that.
        _ = try await undoJournal(at: path, steps: 1)
        #expect(try repo.revParse("main") == before)
        #expect(try git(["diff", "--cached", "--name-only"], path) == "one.txt")
    }

    /// The headline: a preview names the files #0622 would refuse over, and
    /// the undo is refused over exactly those — for a 2-step walk, by the
    /// first step's comparison.
    @Test func laterChangesMatchTheRefusal() async throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        let path = repo.url.path
        try repo.writeUntracked(["one.txt": "1\n", "two.txt": "2\n"])
        try stagePaths(["one.txt"], at: path)
        try stagePaths(["two.txt"], at: path)

        let rows = try await rows(path)
        let clean = try await loadUndoPreview(at: path, firstStep: rows[0].id, finalStep: rows[1].id)
        #expect(clean.laterChanges == [])
        #expect(clean.stagedNow == ["one.txt", "two.txt"])
        #expect(clean.stagedAfter == [])
        #expect(clean.unstagedAfter == ["one.txt", "two.txt"])

        try repo.writeUntracked(["one.txt": "edited after\n"])
        let refused = try await loadUndoPreview(at: path, firstStep: rows[0].id, finalStep: rows[1].id)
        #expect(refused.laterChanges == ["one.txt"])
        await #expect(throws: JournalRestore.Error.laterChangesWouldBeOverwritten(paths: refused.laterChanges)) {
            _ = try await undoJournal(at: path, steps: 2)
        }
    }

    /// Undoing a drop brings the dropped commit back, moving main forward,
    /// and a branch created by the operation is left as it is.
    @Test func undoingADropBringsTheCommitBack() async throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        let path = repo.url.path
        let c = try repo.revParse("main")
        let b = try repo.revParse("main~1")
        try JournalCheckpoint.around(operation: "drop", at: path) { git in
            _ = try git.run(["reset", "-q", "--hard", "HEAD~1"], workingDirectory: path)
            _ = try git.run(["branch", "later"], workingDirectory: path)
        }

        let row = try #require(try await rows(path).first)
        let preview = try await loadUndoPreview(at: path, firstStep: row.id, finalStep: row.id)
        #expect(preview.refMoves == [JournalUndoPreview.RefMove(
            ref: "refs/heads/main", from: b, to: c, direction: .forward)])
        #expect(preview.returning == [JournalUndoPreview.Commit(oid: c, subject: "c")])
        #expect(preview.leaving == [])
        #expect(preview.unrecorded == ["later"])
        #expect(preview.remotes == [])

        _ = try await undoJournal(at: path, steps: 1)
        #expect(try repo.revParse("main") == c)
        #expect(try repo.revParse("later") == b)
    }
}

@Suite("Undo preview, in words")
struct UndoPreviewTextTests {
    private let t0 = Date(timeIntervalSince1970: 1_000_000)
    private let a = "a77f3101" + String(repeating: "0", count: 32)
    private let b = "bd9e7542" + String(repeating: "0", count: 32)

    private func row(_ steps: Int, _ operation: String, blocked: Bool = false) -> JournalUndoRow {
        JournalUndoRow(id: JournalEntryID("01" + String(repeating: "A", count: 24))!, steps: steps,
                       operation: operation, subject: nil, timestamp: t0, actor: "you", blocked: blocked)
    }

    private func preview(moves: [JournalUndoPreview.RefMove] = [], head: RefSnapshot.Head? = nil,
                         returning: [JournalUndoPreview.Commit] = [], leaving: [JournalUndoPreview.Commit] = [],
                         unrecorded: [String] = [], stagedNow: [String] = [], stagedAfter: [String]? = [],
                         laterChanges: [String] = [], remotes: [String] = ["origin"]) -> JournalUndoPreview {
        JournalUndoPreview(refMoves: moves, head: head, returning: returning, leaving: leaving,
                           unrecorded: unrecorded, stagedNow: stagedNow, stagedAfter: stagedAfter,
                           unstagedNow: [], unstagedAfter: [], laterChanges: laterChanges, remotes: remotes)
    }

    @Test func headingAndButtonNameTheStep() {
        #expect(UndoPreviewText.heading(for: row(1, "fixup")) == "Undo Fixup will…")
        #expect(UndoPreviewText.action(for: row(1, "fixup")) == "Undo Fixup")
        #expect(UndoPreviewText.heading(for: row(3, "commit")) == "Undo 3 Steps will…")
    }

    @Test func refMovesReadInUserTerms() {
        #expect(UndoPreviewText.line(for: .init(ref: "refs/heads/main", from: a, to: b, direction: .back))
                == "Move main back a77f310 → bd9e754")
        #expect(UndoPreviewText.line(for: .init(ref: "refs/heads/main", from: a, to: b, direction: .forward))
                == "Move main forward a77f310 → bd9e754")
        #expect(UndoPreviewText.line(for: .init(ref: "refs/remotes/origin/main", from: a, to: b, direction: .moved))
                == "Move origin/main a77f310 → bd9e754")
        #expect(UndoPreviewText.line(for: .init(ref: "refs/tags/v1", from: nil, to: b, direction: .recreated))
                == "Bring back tag v1 at bd9e754")
        #expect(UndoPreviewText.line(for: .symbolic(target: "refs/heads/feature")) == "Switch to feature")
        #expect(UndoPreviewText.line(for: .detached(oid: b)) == "Check out bd9e754 (detached)")
    }

    @Test func fullPreviewLinesInOrder() {
        let lines = UndoPreviewText.lines(of: preview(
            moves: [.init(ref: "refs/heads/main", from: a, to: b, direction: .moved)],
            returning: [.init(oid: b, subject: "Add parser")],
            leaving: [.init(oid: a, subject: "Fold")],
            unrecorded: ["later"], stagedNow: [], stagedAfter: ["one.txt"]),
            boundary: nil, now: t0)
        #expect(lines.map(\.text) == [
            "Move main a77f310 → bd9e754",
            "Commits that return: 1",
            "bd9e754 Add parser",
            "Commits that leave the branches (Redo brings them back): 1",
            "a77f310 Fold",
            "Left as they are: later (created later)",
            "Staged: none → one.txt",
            "Unstaged: unchanged",
            "origin: not affected",
        ])
        #expect(lines.filter { $0.style == .detail }.count == 2)
        #expect(!lines.contains { $0.style == .warning })
    }

    @Test func aRefusalLeadsInWarningStyleAndThePushBoundaryIsStated() {
        let lines = UndoPreviewText.lines(
            of: preview(laterChanges: ["one.txt"], remotes: []),
            boundary: row(3, "push", blocked: true), now: t0.addingTimeInterval(7200))
        #expect(lines.first == UndoPreviewLine(
            "Undo will be refused: it would overwrite changes made after the last operation: one.txt. "
                + "Stash them first.", .warning))
        #expect(lines.map(\.text).suffix(2) == [
            "Undo stops at Push · 2 h: the remote keeps what it has", "No remotes"])
        #expect(lines.map(\.text).contains("Branches and tags: unchanged"))
    }

    @Test func longListsAreCounted() {
        #expect(UndoPreviewText.list(["a", "b", "c", "d", "e"]) == "a, b, c +2 more")
        #expect(UndoPreviewText.change("Staged", now: ["a"], after: nil)
                == "Staged: put back as recorded (a conflicted index)")
        let many = (0..<7).map { JournalUndoPreview.Commit(oid: a, subject: "s\($0)") }
        let lines = UndoPreviewText.lines(of: preview(returning: many), boundary: nil, now: t0)
        #expect(lines.map(\.text).contains("and 2 more"))
    }
}
