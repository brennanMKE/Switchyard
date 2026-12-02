// UndoAfterNoOutcomeEntryTests.swift — edits made after an entry with no outcome stay safe (#0643)
//
// #0622's later-changes check skips itself when the newest entry carries no
// outcome. The #0622 review named three such entries — a Terminal commit,
// a push, a remote rename or removal — and asked whether an Undo after one
// overwrites edits. Measured (2026-12-01, both ref formats): it does not.
// A Terminal commit writes no journal entry (the hook's record goes to
// `refs/switchyard/observed/`, decision 12), so the newest entry is still
// Switchyard's own, with its outcome; and Undo refuses at a push or a remote
// change before anything is written (decisions 32, 41). These tests pin all
// three, so a change to either fact cannot silently start overwriting edits.
// Since #0651 the Terminal commit's own ref move is what refuses first.

import Foundation
import Testing
@testable import YardGit

private let hermetic = ["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_SYSTEM": "/dev/null"]

private func contents(_ repo: FixtureRepository, _ path: String) -> String? {
    try? String(contentsOf: repo.url.appendingPathComponent(path), encoding: .utf8)
}

/// `a.txt` and `b.txt` committed, then `a.txt` changed and committed through
/// the journaled `commitStaged` — the one Switchyard entry, with an outcome.
private func committedRepo(_ format: FixtureRepository.RefFormat) throws -> FixtureRepository {
    var repo = try FixtureRepository(refFormat: format)
    try repo.build([.init("base", files: ["a.txt": "one\n", "b.txt": "b\n"])])
    try repo.writeUntracked(["a.txt": "one\ntwo\n"])
    try GitProcess().run(["add", "a.txt"], workingDirectory: repo.url.path)
    _ = try commitStaged(message: "second", at: repo.url.path, extraEnvironment: hermetic)
    return repo
}

/// True when the entry's anchor tree has no recorded outcome (#0622).
private func hasNoOutcome(_ entry: JournalAnchor.Entry, in repo: FixtureRepository) throws -> Bool {
    let slots = try JournalRestore.anchoredSlots(of: entry, at: repo.url.path, git: GitProcess())
    return slots[JournalAnchor.outcomeWorktreeCommitTreeEntryName] == nil
}

@Test(arguments: FixtureRepository.RefFormat.supported())
func undoAfterATerminalCommitRefusesToOverwriteLaterEdits(format: FixtureRepository.RefFormat) throws {
    let repo = try committedRepo(format)
    defer { repo.destroy() }
    let ctx = try WorktreeContext.resolve(path: repo.url.path)
    let entries = try JournalAnchor.list(in: ctx).count

    // A commit in Terminal, and the record the reference-transaction hook
    // writes for it (`runHook` is what the installed hook runs).
    let before = try repo.revParse("HEAD")
    try repo.writeUntracked(["b.txt": "b\nterminal\n"])
    try GitProcess().run(["commit", "-qam", "terminal"], workingDirectory: repo.url.path)
    let after = try repo.revParse("HEAD")
    let hook = ReferenceTransaction.runHook(
        stateArgument: "committed", environment: [:], in: ctx,
        readStandardInput: { Data("\(before) \(after) refs/heads/main\n".utf8) })
    #expect(hook.recorded != nil, "the hook recorded the Terminal commit")
    #expect(try JournalAnchor.list(in: ctx).count == entries, "…but not as a journal entry")

    try repo.writeUntracked(["b.txt": "b\nterminal\nlater\n", "new.txt": "later\n"])

    // #0651: the Terminal commit moved `main` past the outcome Switchyard's
    // commit recorded, so the cross-tool guard (step 4) refuses before the
    // later-changes check (step 4b) runs. Either refusal keeps the edits.
    #expect(throws: CrossToolGuard.Error.repositoryChanged(divergences: [
        .init(ref: "refs/heads/main", expected: before, actual: after),
    ])) {
        try JournalUndo.undo(in: ctx)
    }
    #expect(try repo.revParse("HEAD") == after)
    #expect(contents(repo, "b.txt") == "b\nterminal\nlater\n")
    #expect(contents(repo, "new.txt") == "later\n")
}

@Test(arguments: FixtureRepository.RefFormat.supported())
func undoAfterAPushRefusesAtThePushAndKeepsLaterEdits(format: FixtureRepository.RefFormat) throws {
    let repo = try committedRepo(format)
    let bare = try repo.addUpstream()
    defer { repo.destroy(); try? FileManager.default.removeItem(at: bare) }
    let ctx = try WorktreeContext.resolve(path: repo.url.path)

    _ = try RemoteSync.push(at: repo.url.path)
    let push = try #require(try JournalAnchor.list(in: ctx).last)
    #expect(try hasNoOutcome(push, in: repo), "a push entry records no outcome")
    try repo.writeUntracked(["a.txt": "one\ntwo\nlater\n", "new.txt": "later\n"])
    let head = try repo.revParse("HEAD")

    #expect(throws: JournalUndo.Error.pushNotUndoable(entry: push.id, requested: 1, available: 0)) {
        try JournalUndo.undo(in: ctx)
    }
    #expect(try repo.revParse("HEAD") == head)
    #expect(contents(repo, "a.txt") == "one\ntwo\nlater\n")
    #expect(contents(repo, "new.txt") == "later\n")
}

@Test(arguments: FixtureRepository.RefFormat.supported())
func undoAfterARemoteRenameRefusesAtTheRenameAndKeepsLaterEdits(format: FixtureRepository.RefFormat) throws {
    let repo = try committedRepo(format)
    let bare = try repo.addUpstream()
    defer { repo.destroy(); try? FileManager.default.removeItem(at: bare) }
    let ctx = try WorktreeContext.resolve(path: repo.url.path)

    try RemoteConfig.rename("origin", to: "upstream", at: repo.url.path)
    let rename = try #require(try JournalAnchor.list(in: ctx).last)
    #expect(try hasNoOutcome(rename, in: repo), "a remote rename entry records no outcome")
    try repo.writeUntracked(["a.txt": "one\ntwo\nlater\n", "new.txt": "later\n"])

    #expect(throws: JournalUndo.Error.remoteChangeNotUndoable(
        operation: RemoteConfig.renameOperation, entry: rename.id, requested: 1, available: 0)) {
        try JournalUndo.undo(in: ctx)
    }
    #expect(contents(repo, "a.txt") == "one\ntwo\nlater\n")
    #expect(contents(repo, "new.txt") == "later\n")
}
