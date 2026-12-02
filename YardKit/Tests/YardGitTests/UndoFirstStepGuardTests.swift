// UndoFirstStepGuardTests.swift — a first undo from the present is guarded too (#0651)
//
// Before #0651 the cross-tool guard ran only when the scoped chain had a
// cursor, so the FIRST undo after an operation compared nothing: another
// tool's ref move since the operation was silently reset. Every entry now
// records the refs its operation left behind (`outcome-refs`), and at the
// present the guard believes those. An entry without them (written before
// #0651, or a bare `JournalCheckpoint.checkpoint`) keeps the old behaviour,
// which `JournalUndoTests.aCheckedOutHeadBehindTheJournalsBackIsStillRefused`
// still pins.

import Foundation
import Testing
@testable import YardGit

private let hermetic = ["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_SYSTEM": "/dev/null"]
private let git = GitProcess()

/// `base` on `main` with `side` at `base`, then `a.txt` changed and committed
/// through the journaled `commitStaged` — the one Switchyard entry. Returns
/// the repository and the commit `base`.
private func committedRepo(
    _ format: FixtureRepository.RefFormat
) throws -> (repo: FixtureRepository, base: String) {
    var repo = try FixtureRepository(refFormat: format)
    try repo.build([.init("base", files: ["a.txt": "one\n"])])
    try repo.branch("side", at: "base")
    try repo.checkout("main")
    let base = try repo.revParse("refs/heads/main")
    try repo.writeUntracked(["a.txt": "one\ntwo\n"])
    try git.run(["add", "a.txt"], workingDirectory: repo.url.path, extraEnvironment: hermetic)
    _ = try commitStaged(message: "second", at: repo.url.path, extraEnvironment: hermetic)
    return (repo, base)
}

@Test(arguments: FixtureRepository.RefFormat.supported())
func aFirstUndoRefusesWhenAnotherToolMovedABranchItWouldWrite(
    format: FixtureRepository.RefFormat
) throws {
    let (repo, base) = try committedRepo(format)
    defer { repo.destroy() }
    let ctx = try WorktreeContext.resolve(path: repo.url.path)
    let second = try repo.revParse("refs/heads/main")

    // Another tool moves `side`, which the undo's target recorded at `base`.
    try git.run(["update-ref", "refs/heads/side", second], workingDirectory: repo.url.path)

    let thrown = #expect(throws: CrossToolGuard.Error.self) {
        try JournalUndo.undo(in: ctx)
    }
    #expect(try #require(thrown) == .repositoryChanged(divergences: [
        .init(ref: "refs/heads/side", expected: base, actual: second),
    ]))
    #expect(try repo.revParse("refs/heads/side") == second, "the other tool's move is kept")
    #expect(try repo.revParse("refs/heads/main") == second, "nothing was undone")
}

@Test(arguments: FixtureRepository.RefFormat.supported())
func aFirstUndoOfTheOperationsOwnMovesStillSucceeds(
    format: FixtureRepository.RefFormat
) throws {
    let (repo, base) = try committedRepo(format)
    defer { repo.destroy() }
    let ctx = try WorktreeContext.resolve(path: repo.url.path)

    try JournalUndo.undo(in: ctx)

    #expect(try repo.revParse("refs/heads/main") == base, "the commit was undone")
}

@Test(arguments: FixtureRepository.RefFormat.supported())
func aFirstUndoAfterARedoToThePresentIsGuardedToo(
    format: FixtureRepository.RefFormat
) throws {
    let (repo, base) = try committedRepo(format)
    defer { repo.destroy() }
    let ctx = try WorktreeContext.resolve(path: repo.url.path)
    let second = try repo.revParse("refs/heads/main")
    try JournalUndo.undo(in: ctx)
    try JournalUndo.redo(in: ctx)  // back at the present: no cursor again
    #expect(try repo.revParse("refs/heads/main") == second)

    try git.run(["update-ref", "refs/heads/side", second], workingDirectory: repo.url.path)

    let thrown = #expect(throws: CrossToolGuard.Error.self) {
        try JournalUndo.undo(in: ctx)
    }
    #expect(try #require(thrown) == .repositoryChanged(divergences: [
        .init(ref: "refs/heads/side", expected: base, actual: second),
    ]))
    #expect(try repo.revParse("refs/heads/side") == second)
}

/// Continue finishes the operation the entry recorded, so its ref move is
/// the operation's own: the undo after it still takes the whole merge back.
@Test(arguments: FixtureRepository.RefFormat.supported())
func undoAfterContinuingAConflictedMergeIsNotRefused(
    format: FixtureRepository.RefFormat
) throws {
    var repo = try FixtureRepository(refFormat: format)
    defer { repo.destroy() }
    try repo.build([
        .init("c1", files: ["f.txt": "l1\nl2\nl3\nl4\nl5\n"]),
        .init("c2", files: ["f.txt": "l1\nl2\nA3\nl4\nl5\n"]),
        .init("f1", parents: ["c1"], files: ["f.txt": "l1\nl2\nB3\nl4\nl5\n"]),
    ])
    try repo.branch("feature", at: "f1")
    try repo.checkout("main")
    let mainBefore = try repo.revParse("refs/heads/main")
    #expect(throws: MergeError.self) {
        _ = try Merge.run(
            branch: "feature", intent: .noFastForward, at: repo.url.path,
            extraEnvironment: hermetic)
    }
    try repo.writeUntracked(["f.txt": "l1\nl2\nM3\nl4\nl5\n"])
    try git.run(["add", "-A"], workingDirectory: repo.url.path, extraEnvironment: hermetic)
    let merged = try ConflictHandoff.runContinue(kind: .merge, at: repo.url.path)
    #expect(merged != mainBefore)
    let ctx = try WorktreeContext.resolve(path: repo.url.path)

    try JournalUndo.undo(in: ctx)

    #expect(try repo.revParse("refs/heads/main") == mainBefore, "the merge was undone")
}
