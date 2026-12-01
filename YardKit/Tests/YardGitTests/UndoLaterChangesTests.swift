// UndoLaterChangesTests.swift — undo never overwrites changes made after the operation (#0622)
//
// Brennan, 2026-11-30: "never overwrite untracked changes." Before #0622 each
// case below undid at exit 0, overwrote the later edit and deleted the new
// untracked file (measured, both ref formats); redo brought them back.

import Foundation
import Testing
@testable import YardGit

private let hermetic = ["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_SYSTEM": "/dev/null"]

private func contents(_ repo: FixtureRepository, _ path: String) -> String? {
    try? String(contentsOf: repo.url.appendingPathComponent(path), encoding: .utf8)
}

/// `a.txt` committed, then modified and staged, then committed through the
/// journaled `commitStaged`.
private func committedRepo(_ format: FixtureRepository.RefFormat) throws -> FixtureRepository {
    var repo = try FixtureRepository(refFormat: format)
    try repo.build([.init("base", files: ["a.txt": "one\n"])])
    try repo.writeUntracked(["a.txt": "one\ntwo\n"])
    try GitProcess().run(["add", "a.txt"], workingDirectory: repo.url.path)
    _ = try commitStaged(message: "second", at: repo.url.path, extraEnvironment: hermetic)
    return repo
}

/// Undo must refuse with exactly `paths`, writing nothing: no entry, `HEAD`
/// where it was.
private func expectRefusal(
    _ paths: [String], in repo: FixtureRepository
) throws {
    let ctx = try WorktreeContext.resolve(path: repo.url.path)
    let head = try repo.revParse("HEAD")
    let entries = try JournalAnchor.list(in: ctx).count
    #expect(throws: JournalRestore.Error.laterChangesWouldBeOverwritten(paths: paths)) {
        try JournalUndo.undo(in: ctx)
    }
    #expect(try repo.revParse("HEAD") == head)
    #expect(try JournalAnchor.list(in: ctx).count == entries)
}

@Test(arguments: FixtureRepository.RefFormat.supported())
func undoRefusesToOverwriteAnEditMadeAfterACommit(format: FixtureRepository.RefFormat) throws {
    let repo = try committedRepo(format)
    defer { repo.destroy() }
    try repo.writeUntracked(["a.txt": "one\ntwo\nlater\n"])

    try expectRefusal(["a.txt"], in: repo)
    #expect(contents(repo, "a.txt") == "one\ntwo\nlater\n")
}

@Test(arguments: FixtureRepository.RefFormat.supported())
func undoRefusesToDeleteAFileCreatedAfterACommit(format: FixtureRepository.RefFormat) throws {
    let repo = try committedRepo(format)
    defer { repo.destroy() }
    try repo.writeUntracked(["new.txt": "later\n"])

    try expectRefusal(["new.txt"], in: repo)
    #expect(contents(repo, "new.txt") == "later\n")
}

@Test(arguments: FixtureRepository.RefFormat.supported())
func undoRefusesToOverwriteAnEditMadeAfterAFixup(format: FixtureRepository.RefFormat) throws {
    var repo = try FixtureRepository(refFormat: format)
    defer { repo.destroy() }
    try repo.build([.init("c1", files: ["a.txt": "1\n"]),
                    .init("c2", files: ["b.txt": "2\n"]),
                    .init("c3", files: ["c.txt": "3\n"])])
    let target = try #require(repo.oids["c2"])
    try repo.writeUntracked(["b.txt": "2 fixed\n"])
    try GitProcess().run(["add", "b.txt"], workingDirectory: repo.url.path)
    _ = try Fixup.run(target: target, at: repo.url.path, extraEnvironment: hermetic)
    try repo.writeUntracked(["c.txt": "3 later\n"])

    try expectRefusal(["c.txt"], in: repo)
    #expect(contents(repo, "c.txt") == "3 later\n")
}

@Test(arguments: FixtureRepository.RefFormat.supported())
func undoRefusesToOverwriteAnEditMadeAfterAStash(format: FixtureRepository.RefFormat) throws {
    var repo = try FixtureRepository(refFormat: format)
    defer { repo.destroy() }
    try repo.build([.init("base", files: ["a.txt": "one\n"])])
    try repo.writeUntracked(["a.txt": "one\nstashed\n"])
    try Stash.push(message: nil, includeUntracked: false, at: repo.url.path)
    try repo.writeUntracked(["a.txt": "one\nlater\n"])

    try expectRefusal(["a.txt"], in: repo)
    #expect(contents(repo, "a.txt") == "one\nlater\n")
    #expect(try Stash.list(at: repo.url.path).count == 1, "the stash must still be listed")
}

/// The operation's own changes are not "later": a pop leaves the stash's
/// edits in the worktree, and undoing it must still take them back out.
@Test(arguments: FixtureRepository.RefFormat.supported())
func undoOfAStashPopStillRunsWhenNothingChangedSince(format: FixtureRepository.RefFormat) throws {
    var repo = try FixtureRepository(refFormat: format)
    defer { repo.destroy() }
    try repo.build([.init("base", files: ["a.txt": "one\n"])])
    try repo.writeUntracked(["a.txt": "one\nstashed\n"])
    try Stash.push(message: nil, includeUntracked: false, at: repo.url.path)
    let stash = try #require(try Stash.list(at: repo.url.path).first)
    try Stash.pop(oid: stash.oid, at: repo.url.path)
    #expect(contents(repo, "a.txt") == "one\nstashed\n")

    let ctx = try WorktreeContext.resolve(path: repo.url.path)
    try JournalUndo.undo(in: ctx)

    #expect(contents(repo, "a.txt") == "one\n")
}

/// A change made after an undo is just as much a later change to redo.
@Test(arguments: FixtureRepository.RefFormat.supported())
func redoRefusesToOverwriteAnEditMadeAfterTheUndo(format: FixtureRepository.RefFormat) throws {
    let repo = try committedRepo(format)
    defer { repo.destroy() }
    let ctx = try WorktreeContext.resolve(path: repo.url.path)
    try JournalUndo.undo(in: ctx)
    try repo.writeUntracked(["a.txt": "one\ntwo\nafter undo\n"])

    #expect(throws: JournalRestore.Error.laterChangesWouldBeOverwritten(paths: ["a.txt"])) {
        try JournalUndo.redo(in: ctx)
    }
    #expect(contents(repo, "a.txt") == "one\ntwo\nafter undo\n")
}

/// Abort's escape hatch: `discardingLaterChanges` restores anyway.
@Test(arguments: FixtureRepository.RefFormat.supported())
func discardingLaterChangesUndoesAnyway(format: FixtureRepository.RefFormat) throws {
    let repo = try committedRepo(format)
    defer { repo.destroy() }
    try repo.writeUntracked(["a.txt": "one\ntwo\nlater\n"])
    let ctx = try WorktreeContext.resolve(path: repo.url.path)

    try JournalUndo.undo(discardingLaterChanges: true, in: ctx)

    #expect(contents(repo, "a.txt") == "one\ntwo\n")
}
