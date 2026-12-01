// JournalLabelTests.swift — journaled history operations record a subject (#0645)
//
// NO NETWORK and NO SIGNING KEY: FixtureRepository sets commit.gpgsign=false
// and the hermetic environment blanks global and system config.

import Foundation
import Testing
@testable import YardGit

private let hermetic = ["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_SYSTEM": "/dev/null"]

/// `main`: "Add parser" ← "Fix typo" ← "Tidy imports", one file each.
private func threeCommitRepo() throws -> FixtureRepository {
    var repo = try FixtureRepository()
    try repo.build([
        .init("a", message: "Add parser"),
        .init("b", message: "Fix typo"),
        .init("c", message: "Tidy imports"),
    ])
    return repo
}

/// The newest journal entry's `label`.
private func newestLabel(_ repo: FixtureRepository) throws -> String? {
    let ctx = try WorktreeContext.resolve(path: repo.url.path)
    return try JournalList.list(in: ctx).items.last?.metadata?.label
}

// MARK: - The helper

@Test func subjectOfMessageIsTheFirstNonBlankLineTrimmed() {
    #expect(JournalLabel.subject(ofMessage: "\n  Record round cost  \n\nBody.\n") == "Record round cost")
    #expect(JournalLabel.subject(ofMessage: "One line") == "One line")
    #expect(JournalLabel.subject(ofMessage: "") == nil)
    #expect(JournalLabel.subject(ofMessage: "  \n\t\n") == nil)
}

@Test func subjectOfCommitReadsTheSubjectAndIsNilForAnUnknownRevision() throws {
    let repo = try threeCommitRepo()
    defer { repo.destroy() }
    #expect(JournalLabel.subject(ofCommit: "HEAD~1", at: repo.url.path, git: GitProcess()) == "Fix typo")
    #expect(JournalLabel.subject(ofCommit: "no-such-ref", at: repo.url.path, git: GitProcess()) == nil)
}

// MARK: - New-message operations: the new message's subject

@Test func commitRecordsTheMessageSubject() throws {
    let repo = try threeCommitRepo()
    defer { repo.destroy() }
    try "new\n".write(toFile: repo.url.path + "/new.txt", atomically: true, encoding: .utf8)
    try stagePaths(["new.txt"], at: repo.url.path)

    _ = try commitStaged(message: "Record round cost\n\nWhy.", at: repo.url.path, extraEnvironment: hermetic)

    #expect(try newestLabel(repo) == "Record round cost")
}

@Test func amendRecordsTheNewMessageSubject() throws {
    let repo = try threeCommitRepo()
    defer { repo.destroy() }

    try AmendHead.run(message: "Tidy imports, again", at: repo.url.path, extraEnvironment: hermetic)

    #expect(try newestLabel(repo) == "Tidy imports, again")
}

@Test func squashRecordsTheCombinedMessageSubject() throws {
    let repo = try threeCommitRepo()
    defer { repo.destroy() }

    _ = try Squash.run(message: "Fix typo and tidy", at: repo.url.path, extraEnvironment: hermetic)

    #expect(try newestLabel(repo) == "Fix typo and tidy")
}

// MARK: - Operations on an existing commit: that commit's subject, read before

@Test func fixupRecordsTheFoldedCommitsSubject() throws {
    let repo = try threeCommitRepo()
    defer { repo.destroy() }

    _ = try Rewrite.fixup(commit: "HEAD~1", at: repo.url.path, extraEnvironment: hermetic)

    #expect(try newestLabel(repo) == "Fix typo")
}

@Test func rewordRecordsTheOriginalSubject() throws {
    let repo = try threeCommitRepo()
    defer { repo.destroy() }

    _ = try Rewrite.reword(commit: "HEAD~1", message: "Fix the typo", at: repo.url.path,
                           extraEnvironment: hermetic)

    #expect(try newestLabel(repo) == "Fix typo")
}

@Test func dropRecordsTheDroppedCommitsSubject() throws {
    let repo = try threeCommitRepo()
    defer { repo.destroy() }

    _ = try Rewrite.drop(commit: "HEAD~1", at: repo.url.path, extraEnvironment: hermetic)

    #expect(try newestLabel(repo) == "Fix typo")
}

@Test func reorderRecordsTheMovedCommitsSubject() throws {
    let repo = try threeCommitRepo()
    defer { repo.destroy() }

    _ = try Rewrite.reorder(commit: "HEAD", position: .before, reference: "HEAD~1",
                            at: repo.url.path, extraEnvironment: hermetic)

    #expect(try newestLabel(repo) == "Tidy imports")
}

@Test func setTipRecordsTheNewTipsSubject() throws {
    let repo = try threeCommitRepo()
    defer { repo.destroy() }

    _ = try Rewrite.setTip(commit: "HEAD~2", at: repo.url.path, extraEnvironment: hermetic)

    #expect(try newestLabel(repo) == "Add parser")
}

@Test func revertRecordsTheRevertedCommitsSubject() throws {
    let repo = try threeCommitRepo()
    defer { repo.destroy() }

    _ = try Replay.revert(commit: "HEAD", at: repo.url.path, extraEnvironment: hermetic)

    #expect(try newestLabel(repo) == "Tidy imports")
}

@Test func stagedFixupRecordsTheTargetsSubject() throws {
    let repo = try threeCommitRepo()
    defer { repo.destroy() }
    try "new\n".write(toFile: repo.url.path + "/new.txt", atomically: true, encoding: .utf8)
    try stagePaths(["new.txt"], at: repo.url.path)

    _ = try Fixup.run(target: "HEAD~2", at: repo.url.path, extraEnvironment: hermetic)

    #expect(try newestLabel(repo) == "Add parser")
}

// MARK: - Branch operations: the ref name as given

@Test func mergeAndRebaseOntoRecordTheBranchName() throws {
    var repo = try FixtureRepository()
    defer { repo.destroy() }
    try repo.build([.init("a", message: "Add parser")])
    try repo.branch("feature")
    try repo.checkout("feature")
    try repo.build([.init("f", message: "Feature work")])
    try repo.checkout("main")
    try repo.build([.init("b", message: "Fix typo")])

    _ = try Merge.run(branch: "feature", intent: .noFastForward, at: repo.url.path,
                      extraEnvironment: hermetic)
    #expect(try newestLabel(repo) == "feature")

    try repo.checkout("feature")
    _ = try Rewrite.rebaseOnto(base: "main~1", at: repo.url.path, extraEnvironment: hermetic)
    #expect(try newestLabel(repo) == "main~1")
}
