// JournalRefusalTests.swift — #0625: undo and redo refusals in plain words.
//
// The two refusals with their own wording are produced by the real engine
// against fixtures and fed through `JournalRefusal.make`, so a change to
// either error's shape fails here; the remaining sentences are pure values.

import Foundation
import Testing
import YardGit
import YardUI

@Suite("Undo refusals, from the engine")
struct JournalRefusalEngineTests {
    private func git(_ args: [String], _ path: String) throws {
        _ = try GitProcess().run(args, workingDirectory: path)
    }

    /// Another tool moves `main` after an undo; the redo is refused, and the
    /// alert names main with the value the step expected and the value now,
    /// and offers Show in Map for main.
    @Test func aRefMovedOutsideSwitchyardIsNamedWithBothValues() async throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        let path = repo.url.path
        let tip = try repo.revParse("main")
        try repo.writeUntracked(["one.txt": "1\n"])
        try stagePaths(["one.txt"], at: path)
        _ = try commitStaged(message: "Add one", at: path)
        _ = try await undoJournal(at: path)
        #expect(try repo.revParse("main") == tip)

        let foreign = try repo.revParse("main~1")
        try git(["update-ref", "refs/heads/main", foreign], path)
        var thrown: (any Error)?
        do { _ = try await redoJournal(at: path) } catch { thrown = error }
        let error = try #require(thrown)

        let refusal = JournalRefusal.make(for: error, redo: true, operation: "commit")
        #expect(refusal.title == "Couldn’t Redo Commit")
        #expect(refusal.message == "main was changed outside Switchyard since this step "
            + "(expected \(tip.prefix(7)), now \(foreign.prefix(7)))"
            + "\n\nRedo would overwrite that, so nothing was changed.")
        #expect(refusal.action == .showInMap(ref: "refs/heads/main"))
        // Refused: main is where the other tool put it.
        #expect(try repo.revParse("main") == foreign)
    }

    /// A file edited after the commit: the undo is refused, and the alert
    /// names the file, says nothing changed, and offers Show Changes —
    /// never "stash them first", which a journaled stash cannot do (#0622).
    @Test func laterEditsAreNamedAndShowChangesIsOffered() async throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        let path = repo.url.path
        try repo.writeUntracked(["one.txt": "1\n"])
        try stagePaths(["one.txt"], at: path)
        _ = try commitStaged(message: "Add one", at: path)
        try repo.writeUntracked(["one.txt": "edited after\n", "new.txt": "new\n"])

        var thrown: (any Error)?
        do { _ = try await undoJournal(at: path) } catch { thrown = error }
        let error = try #require(thrown)

        let refusal = JournalRefusal.make(for: error, redo: false, operation: "commit")
        #expect(refusal.title == "Couldn’t Undo Commit")
        #expect(refusal.message == "These files changed after Commit, and undoing would overwrite "
            + "them: new.txt, one.txt.\n\nNothing was changed.")
        #expect(refusal.action == .showChanges)
        #expect(!refusal.message.contains("Stash"))
        // #0650: and Stash & Undo, for the same one step.
        #expect(refusal.stashAndUndoSteps == 1)
    }

    /// #0650: the alert's Stash & Undo — the same undo with the stash
    /// message the alert names — undoes the commit and keeps both later
    /// changes in one stash, named after the operation.
    @Test func stashAndUndoUndoesAndKeepsTheLaterEditsInAStash() async throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        let path = repo.url.path
        let tip = try repo.revParse("main")
        try repo.writeUntracked(["one.txt": "1\n"])
        try stagePaths(["one.txt"], at: path)
        _ = try commitStaged(message: "Add one", at: path)
        try repo.writeUntracked(["one.txt": "edited after\n", "new.txt": "new\n"])

        let reports = try await undoJournal(
            at: path, stashingLaterChanges: JournalRefusal.stashMessage(operation: "commit"))

        #expect(try repo.revParse("main") == tip)
        #expect(!FileManager.default.fileExists(atPath: path + "/new.txt"))
        let stashes = try await Stash.list(at: path)
        #expect(stashes.map(\.oid) == [try #require(reports.first?.stashed)])
        #expect(stashes.first?.message.hasSuffix("Changes made after Commit") == true)
        #expect(try await GitProcess().run(["show", "stash@{0}:one.txt"], workingDirectory: path).text
                == "edited after\n")
    }
}

@Suite("Undo refusals, in words")
struct JournalRefusalTextTests {
    private let a = String(repeating: "a", count: 40)
    private let b = String(repeating: "b", count: 40)

    @Test func eachDivergenceShapeHasItsSentence() {
        #expect(JournalRefusal.line(for: .init(ref: "refs/heads/main", expected: a, actual: b))
            == "main was changed outside Switchyard since this step (expected aaaaaaa, now bbbbbbb)")
        #expect(JournalRefusal.line(for: .init(ref: "refs/heads/topic", expected: nil, actual: b))
            == "topic was created outside Switchyard since this step (now bbbbbbb)")
        #expect(JournalRefusal.line(for: .init(ref: "refs/tags/v1", expected: a, actual: nil))
            == "v1 was deleted outside Switchyard since this step (expected aaaaaaa)")
        #expect(JournalRefusal.line(for: .init(
            ref: "HEAD", expected: "ref:refs/heads/main", actual: "ref:refs/heads/side"))
            == "The checked-out branch was changed outside Switchyard since this step "
            + "(expected main, now side)")
        #expect(JournalRefusal.line(for: .init(ref: "HEAD", expected: "ref:refs/heads/main", actual: b))
            == "The checked-out branch was changed outside Switchyard since this step "
            + "(expected main, now bbbbbbb)")
    }

    /// Show in Map goes to the first ref that still exists: a deleted ref
    /// is skipped, a symbolic HEAD becomes its branch, a detached one HEAD.
    @Test func showInMapTargetsTheFirstRefThatStillExists() {
        let deleted = CrossToolGuard.Divergence(ref: "refs/heads/gone", expected: a, actual: nil)
        let moved = CrossToolGuard.Divergence(ref: "refs/heads/main", expected: a, actual: b)
        let error = CrossToolGuard.Error.repositoryChanged(divergences: [deleted, moved])
        let refusal = JournalRefusal.make(for: error, redo: false, steps: 2, operation: "fixup")
        #expect(refusal.title == "Couldn’t Undo 2 Steps")
        #expect(refusal.action == .showInMap(ref: "refs/heads/main"))
        #expect(refusal.message.hasPrefix("gone was deleted outside Switchyard since this step "
            + "(expected aaaaaaa)\nmain was changed"))
        #expect(refusal.message.hasSuffix("\n\nUndo would overwrite that, so nothing was changed."))

        #expect(JournalRefusal.mapTarget(of: .init(
            ref: "HEAD", expected: "ref:refs/heads/main", actual: "ref:refs/heads/side")) == "refs/heads/side")
        #expect(JournalRefusal.mapTarget(of: .init(ref: "HEAD", expected: "ref:refs/heads/main", actual: b))
            == "HEAD")
        #expect(JournalRefusal.make(
            for: CrossToolGuard.Error.repositoryChanged(divergences: [deleted]),
            redo: false, operation: nil).action == nil)
    }

    @Test func longPathListsAreCounted() {
        let paths = (1...7).map { "f\($0).txt" }
        #expect(JournalRefusal.list(paths) == "f1.txt, f2.txt, f3.txt, f4.txt, f5.txt and 2 more")
        let refusal = JournalRefusal.make(
            for: JournalRestore.Error.laterChangesWouldBeOverwritten(paths: ["a.txt"]),
            redo: true, operation: "fixup")
        #expect(refusal.title == "Couldn’t Redo Fixup")
        #expect(refusal.message == "These files changed after the undo, and redoing would overwrite "
            + "them: a.txt.\n\nNothing was changed.")
    }

    /// Anything else keeps the engine's message and offers no button; an
    /// unmapped operation leaves the plain title.
    /// #0650: Stash & Undo is offered for an undo of any length, never for
    /// a redo, and never for a moved ref.
    @Test func stashAndUndoIsOfferedOnlyForAnUndosLaterChanges() {
        let later = JournalRestore.Error.laterChangesWouldBeOverwritten(paths: ["a.txt"])
        #expect(JournalRefusal.make(for: later, redo: false, steps: 3, operation: nil).stashAndUndoSteps == 3)
        #expect(JournalRefusal.make(for: later, redo: true, operation: "commit").stashAndUndoSteps == nil)
        let moved = CrossToolGuard.Error.repositoryChanged(divergences: [
            .init(ref: "refs/heads/main", expected: a, actual: b)])
        #expect(JournalRefusal.make(for: moved, redo: false, operation: "commit").stashAndUndoSteps == nil)
        #expect(JournalRefusal.stashMessage(operation: "fixup") == "Changes made after Fixup")
        #expect(JournalRefusal.stashMessage(operation: nil) == "Changes made after the last operation")
    }

    @Test func otherErrorsKeepTheEngineMessage() {
        let error = JournalUndo.Error.nothingToUndo(requested: 1, available: 0)
        let refusal = JournalRefusal.make(for: error, redo: false, operation: "mystery")
        #expect(refusal.title == "Couldn’t Undo")
        #expect(refusal.message == String(describing: error))
        #expect(refusal.action == nil)
    }
}
