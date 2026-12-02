// StashAndUndoTests.swift — Stash & Undo: later changes go into a stash, in the same step (#0650)
//
// #0622 refuses an undo that would overwrite changes made after the
// operation. Brennan, 2026-11-30: offer to stash them first. It cannot be
// two steps (measured in #0622's planning): a journaled stash push becomes
// the newest entry, so the Undo undoes the stash; an unjournaled one is
// rewound out of the list by the restore. So `JournalUndo.undo(stashingLaterChanges:)`
// stashes exactly the refused paths inside the restore, after every other
// refusal, and puts the stash back on top of the list the restore rewound.

import Foundation
import Testing
@testable import YardGit

private let hermetic = ["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_SYSTEM": "/dev/null"]
private let git = GitProcess()
private let message = "Changes made after Commit"

private func contents(_ repo: FixtureRepository, _ path: String) -> String? {
    try? String(contentsOf: repo.url.appendingPathComponent(path), encoding: .utf8)
}

/// `git show <spec>`, the stashed file's content.
private func show(_ spec: String, in repo: FixtureRepository) throws -> String {
    try git.run(["show", spec], workingDirectory: repo.url.path).text
}

/// `a.txt` committed, then changed and committed through the journaled
/// `commitStaged`; `side` at `base`.
private func committedRepo(_ format: FixtureRepository.RefFormat) throws -> FixtureRepository {
    var repo = try FixtureRepository(refFormat: format)
    try repo.build([.init("base", files: ["a.txt": "one\n"])])
    try repo.branch("side", at: "base")
    try repo.checkout("main")
    try repo.writeUntracked(["a.txt": "one\ntwo\n"])
    try git.run(["add", "a.txt"], workingDirectory: repo.url.path)
    _ = try commitStaged(message: "second", at: repo.url.path, extraEnvironment: hermetic)
    return repo
}

@Test(arguments: FixtureRepository.RefFormat.supported())
func stashAndUndoKeepsAnEditMadeAfterACommitInAStash(format: FixtureRepository.RefFormat) throws {
    let repo = try committedRepo(format)
    defer { repo.destroy() }
    let ctx = try WorktreeContext.resolve(path: repo.url.path)
    let base = try repo.revParse("main~1")
    let entries = try JournalAnchor.list(in: ctx).count
    try repo.writeUntracked(["a.txt": "one\ntwo\nlater\n"])

    let reports = try JournalUndo.undo(stashingLaterChanges: message, in: ctx)

    #expect(try repo.revParse("HEAD") == base, "the commit is undone")
    #expect(contents(repo, "a.txt") == "one\ntwo\n", "the pre-commit file, as staged then")
    let stashes = try Stash.list(at: repo.url.path)
    #expect(stashes.count == 1)
    #expect(stashes.first?.oid == reports.first?.stashed)
    #expect(stashes.first?.message.hasSuffix(": " + message) == true)
    #expect(try show("stash@{0}:a.txt", in: repo) == "one\ntwo\nlater\n", "the edit is in the stash")
    #expect(try JournalAnchor.list(in: ctx).count == entries + 1, "one step: one traversal entry")
}

@Test(arguments: FixtureRepository.RefFormat.supported())
func stashAndUndoKeepsAFileCreatedAfterACommitInTheStash(format: FixtureRepository.RefFormat) throws {
    let repo = try committedRepo(format)
    defer { repo.destroy() }
    let ctx = try WorktreeContext.resolve(path: repo.url.path)
    try repo.writeUntracked(["new.txt": "later\n"])

    try JournalUndo.undo(stashingLaterChanges: message, in: ctx)

    #expect(contents(repo, "new.txt") == nil)
    // An untracked file lives in the stash's third parent.
    #expect(try show("stash@{0}^3:new.txt", in: repo) == "later\n")
}

/// Undoing a pop: the pop's own change to `a.txt` is the operation's, the
/// edit on top of it is later. Only the later-changed paths are stashed, so
/// `a.txt` goes in whole (pop + edit) and `b.txt`, which only the pop
/// touched, is taken back by the undo as usual.
@Test(arguments: FixtureRepository.RefFormat.supported())
func stashAndUndoOfAPopStashesOnlyThePathsChangedLater(format: FixtureRepository.RefFormat) throws {
    var repo = try FixtureRepository(refFormat: format)
    defer { repo.destroy() }
    try repo.build([.init("base", files: ["a.txt": "one\n", "b.txt": "bee\n"])])
    try repo.writeUntracked(["a.txt": "one\nstashed\n", "b.txt": "bee\nstashed\n"])
    try Stash.push(message: "first", includeUntracked: false, at: repo.url.path)
    let first = try #require(try Stash.list(at: repo.url.path).first)
    try Stash.pop(oid: first.oid, at: repo.url.path)
    try repo.writeUntracked(["a.txt": "one\nstashed\nlater\n"])
    let ctx = try WorktreeContext.resolve(path: repo.url.path)

    let reports = try JournalUndo.undo(stashingLaterChanges: message, in: ctx)

    #expect(contents(repo, "a.txt") == "one\n")
    #expect(contents(repo, "b.txt") == "bee\n", "the pop's own change is undone, not stashed")
    let stashes = try Stash.list(at: repo.url.path)
    #expect(stashes.map(\.oid) == [try #require(reports.first?.stashed), first.oid],
            "the new stash on top of the one the undo brought back")
    #expect(try show("stash@{0}:a.txt", in: repo) == "one\nstashed\nlater\n")
    #expect(try show("stash@{0}:b.txt", in: repo) == "bee\n", "b.txt was not stashed")
}

/// Redo reverses the one step: the commit is back, the later edit stays in
/// the stash (Redo does not apply it), and the stash is listed once.
@Test(arguments: FixtureRepository.RefFormat.supported())
func redoAfterStashAndUndoBringsTheCommitBackAndKeepsTheStash(format: FixtureRepository.RefFormat) throws {
    let repo = try committedRepo(format)
    defer { repo.destroy() }
    let ctx = try WorktreeContext.resolve(path: repo.url.path)
    let second = try repo.revParse("HEAD")
    try repo.writeUntracked(["a.txt": "one\ntwo\nlater\n"])
    let stashed = try #require(try JournalUndo.undo(stashingLaterChanges: message, in: ctx).first?.stashed)

    try JournalUndo.redo(in: ctx)

    #expect(try repo.revParse("HEAD") == second)
    #expect(contents(repo, "a.txt") == "one\ntwo\n")
    #expect(try Stash.list(at: repo.url.path).map(\.oid) == [stashed])
}

@Test(arguments: FixtureRepository.RefFormat.supported())
func stashAndUndoWithNoLaterChangesStashesNothing(format: FixtureRepository.RefFormat) throws {
    let repo = try committedRepo(format)
    defer { repo.destroy() }
    let ctx = try WorktreeContext.resolve(path: repo.url.path)

    let reports = try JournalUndo.undo(stashingLaterChanges: message, in: ctx)

    #expect(reports.first?.stashed == nil)
    #expect(try Stash.list(at: repo.url.path).isEmpty)
    #expect(try repo.revParse("HEAD") == repo.revParse("main"))
    #expect(contents(repo, "a.txt") == "one\ntwo\n")
}

/// Another refusal comes first: nothing is stashed, the edit stays put.
@Test(arguments: FixtureRepository.RefFormat.supported())
func stashAndUndoStashesNothingWhenTheGuardRefuses(format: FixtureRepository.RefFormat) throws {
    let repo = try committedRepo(format)
    defer { repo.destroy() }
    let ctx = try WorktreeContext.resolve(path: repo.url.path)
    try git.run(["update-ref", "refs/heads/side", try repo.revParse("HEAD")],
                workingDirectory: repo.url.path)
    try repo.writeUntracked(["a.txt": "one\ntwo\nlater\n"])

    #expect(throws: CrossToolGuard.Error.self) {
        try JournalUndo.undo(stashingLaterChanges: message, in: ctx)
    }
    #expect(try Stash.list(at: repo.url.path).isEmpty)
    #expect(contents(repo, "a.txt") == "one\ntwo\nlater\n")
}

// MARK: - A later restore keeps the stash listed (#0652)
//
// Every restore rewinds the stash list to its target's (#0490). A stash
// Stash & Undo made after the target was never in that list, so without
// #0652 a later Undo — after a Redo, or one step deeper — took it out (the
// commit stayed reachable only through the journal). The rule: a restore
// keeps, on top, every Stash & Undo stash recorded by an entry newer than
// its target that is still listed when it starts.

/// `path` written with `text`, staged and committed through the journal.
private func journaledCommit(_ repo: FixtureRepository, _ path: String, _ text: String,
                             _ subject: String) throws {
    try repo.writeUntracked([path: text])
    try git.run(["add", path], workingDirectory: repo.url.path)
    _ = try commitStaged(message: subject, at: repo.url.path, extraEnvironment: hermetic)
}

@Test(arguments: FixtureRepository.RefFormat.supported())
func anUndoAfterARedoKeepsTheStashAndUndoStashListed(format: FixtureRepository.RefFormat) throws {
    let repo = try committedRepo(format)
    defer { repo.destroy() }
    let ctx = try WorktreeContext.resolve(path: repo.url.path)
    let base = try repo.revParse("main~1")
    try repo.writeUntracked(["a.txt": "one\ntwo\nlater\n"])
    let stashed = try #require(try JournalUndo.undo(stashingLaterChanges: message, in: ctx).first?.stashed)
    try JournalUndo.redo(in: ctx)

    try JournalUndo.undo(in: ctx)

    #expect(try repo.revParse("HEAD") == base, "the commit is undone again")
    #expect(try Stash.list(at: repo.url.path).map(\.oid) == [stashed], "the stash is still listed")
    #expect(try show("stash@{0}:a.txt", in: repo) == "one\ntwo\nlater\n")
}

@Test(arguments: FixtureRepository.RefFormat.supported())
func aDeeperUndoKeepsTheStashAndUndoStashListed(format: FixtureRepository.RefFormat) throws {
    let repo = try committedRepo(format)
    defer { repo.destroy() }
    try journaledCommit(repo, "a.txt", "one\ntwo\nthree\n", "third")
    let ctx = try WorktreeContext.resolve(path: repo.url.path)
    let first = try repo.revParse("main~2")
    try repo.writeUntracked(["new.txt": "later\n"])
    let stashed = try #require(try JournalUndo.undo(stashingLaterChanges: message, in: ctx).first?.stashed)

    try JournalUndo.undo(in: ctx)

    #expect(try repo.revParse("HEAD") == first, "both commits are undone")
    let stashes = try Stash.list(at: repo.url.path)
    #expect(stashes.map(\.oid) == [stashed], "the stash is still listed")
    #expect(stashes.first?.message.hasSuffix(": " + message) == true, "with its own message")
    #expect(contents(repo, "new.txt") == nil)
}

/// The undo takes back the older "old" push, so "old" leaves the list —
/// that is the undo — but the later-changes stash stays.
@Test(arguments: FixtureRepository.RefFormat.supported())
func undoingAnOlderStashPushKeepsOnlyTheStashAndUndoStash(format: FixtureRepository.RefFormat) throws {
    var repo = try FixtureRepository(refFormat: format)
    defer { repo.destroy() }
    try repo.build([.init("base", files: ["a.txt": "one\n", "b.txt": "bee\n"])])
    try repo.writeUntracked(["b.txt": "bee\nold\n"])
    try Stash.push(message: "old", includeUntracked: false, at: repo.url.path)
    try journaledCommit(repo, "a.txt", "one\ntwo\n", "second")
    let ctx = try WorktreeContext.resolve(path: repo.url.path)
    try repo.writeUntracked(["a.txt": "one\ntwo\nlater\n"])
    let stashed = try #require(try JournalUndo.undo(stashingLaterChanges: message, in: ctx).first?.stashed)
    let old = try #require(try Stash.list(at: repo.url.path).last?.oid)
    #expect(try Stash.list(at: repo.url.path).map(\.oid) == [stashed, old])

    try JournalUndo.undo(in: ctx)

    #expect(try Stash.list(at: repo.url.path).map(\.oid) == [stashed], "old is undone, the later changes stay")
    #expect(contents(repo, "b.txt") == "bee\nold\n", "the push is undone")
}

/// With an older stash listed, the deeper undo's target records
/// `refs/stash` at that stash, and so does the cursor — while the live
/// `refs/stash` is the Stash & Undo stash. That is Switchyard's own stash,
/// not another tool's move, so the guard lets the undo through.
@Test(arguments: FixtureRepository.RefFormat.supported())
func theGuardDoesNotRefuseOverTheStashAndUndoStash(format: FixtureRepository.RefFormat) throws {
    var repo = try FixtureRepository(refFormat: format)
    defer { repo.destroy() }
    try repo.build([.init("base", files: ["a.txt": "one\n", "b.txt": "bee\n"])])
    try repo.writeUntracked(["b.txt": "bee\nold\n"])
    try Stash.push(message: "old", includeUntracked: false, at: repo.url.path)
    let old = try #require(try Stash.list(at: repo.url.path).first?.oid)
    try journaledCommit(repo, "a.txt", "one\ntwo\n", "second")
    try journaledCommit(repo, "a.txt", "one\ntwo\nthree\n", "third")
    let ctx = try WorktreeContext.resolve(path: repo.url.path)
    let base = try repo.revParse("main~2")
    try repo.writeUntracked(["a.txt": "one\ntwo\nthree\nlater\n"])
    let stashed = try #require(try JournalUndo.undo(stashingLaterChanges: message, in: ctx).first?.stashed)

    try JournalUndo.undo(in: ctx)

    #expect(try repo.revParse("HEAD") == base, "both commits are undone")
    #expect(try Stash.list(at: repo.url.path).map(\.oid) == [stashed, old])
}

/// The rule keeps stashes made after the target only. Dropping the stash,
/// undoing the drop and redoing it restores an entry newer than the
/// Stash & Undo step, so the drop is redone and the stash stays out.
@Test(arguments: FixtureRepository.RefFormat.supported())
func redoingADropOfTheStashAndUndoStashLeavesItOut(format: FixtureRepository.RefFormat) throws {
    let repo = try committedRepo(format)
    defer { repo.destroy() }
    let ctx = try WorktreeContext.resolve(path: repo.url.path)
    try repo.writeUntracked(["a.txt": "one\ntwo\nlater\n"])
    let stashed = try #require(try JournalUndo.undo(stashingLaterChanges: message, in: ctx).first?.stashed)
    try Stash.drop(oid: stashed, at: repo.url.path)
    try JournalUndo.undo(in: ctx)
    #expect(try Stash.list(at: repo.url.path).map(\.oid) == [stashed], "Undo Drop brings it back")

    try JournalUndo.redo(in: ctx)

    #expect(try Stash.list(at: repo.url.path).isEmpty, "Redo Drop drops it again")
}
