// AbsorbPreviewTests.swift — Fix Up into Earlier Commits… (#0628)

import Foundation
import Testing
@testable import YardGit
@testable import YardUI

private let git = GitProcess()

private func staged(_ id: String, _ path: String, _ header: String) -> FileDiff {
    let hunk = Hunk(id: id, path: path, oldStart: 1, oldCount: 1, newStart: 1, newCount: 1,
                    header: header, body: ["-a", "+b"])
    return FileDiff(path: path, oldMode: nil, newMode: nil, isBinary: false,
                    headerText: "diff --git a/\(path) b/\(path)", hunks: [hunk])
}

@Test func thePreviewGroupsHunksUnderTheirCommitsNewestFirstAndListsWhatStaysStaged() {
    let plan = AbsorbPlan(hunks: [
        AbsorbHunkOutcome(hunkID: "h1", path: "a.txt", leftStaged: false, target: "old1111aaaa", reason: nil),
        AbsorbHunkOutcome(hunkID: "h2", path: "b.txt", leftStaged: false, target: "new2222bbbb", reason: nil),
        AbsorbHunkOutcome(hunkID: "h3", path: "a.txt", leftStaged: false, target: "old1111aaaa", reason: nil),
        AbsorbHunkOutcome(hunkID: "h4", path: "n.txt", leftStaged: true, target: nil,
                          reason: "hunk touches no line of HEAD's file"),
    ])
    let preview = AbsorbPreview(
        plan: plan,
        staged: [staged("h1", "a.txt", "@@ -1 +1 @@"), staged("h2", "b.txt", "@@ -4 +4 @@")],
        commits: [(oid: "new2222bbbb", subject: "newer"), (oid: "old1111aaaa", subject: "older")])

    #expect(preview.targets.map(\.id) == ["new2222bbbb", "old1111aaaa"])
    #expect(preview.targets.map(\.subject) == ["newer", "older"])
    #expect(preview.targets.map(\.shortID) == ["new2222", "old1111"])
    #expect(preview.targets[1].hunks.map(\.id) == ["h1", "h3"])
    #expect(preview.targets[0].hunks.map(\.header) == ["@@ -4 +4 @@"])
    #expect(preview.targets[1].hunks.map(\.header) == ["@@ -1 +1 @@", ""],
            "a hunk the staged listing does not have shows no header")
    #expect(preview.leftStaged.map(\.hunk.path) == ["n.txt"])
    #expect(preview.leftStaged.map(\.reason) == ["hunk touches no line of HEAD's file"])
    #expect(preview.movedCount == 3)
    #expect(preview.confirmTitle == "Fix Up 3 Hunks")
    #expect(preview.summary == "3 staged hunks will be folded into 2 earlier commits. 1 hunk stays staged.")
}

@Test func aPreviewWithNothingToMoveSaysSoAndOneHunkIsSingular() {
    let none = AbsorbPreview(
        plan: AbsorbPlan(hunks: [
            AbsorbHunkOutcome(hunkID: "h", path: "a.txt", leftStaged: true, target: nil, reason: "mixed"),
        ]),
        staged: [], commits: [])
    #expect(none.targets.isEmpty)
    #expect(none.movedCount == 0)
    #expect(none.summary
            == "No staged hunk has one earlier commit that last touched all its lines. 1 hunk stays staged.")

    let one = AbsorbPreview(
        plan: AbsorbPlan(hunks: [
            AbsorbHunkOutcome(hunkID: "h", path: "a.txt", leftStaged: false, target: "c0ffee0", reason: nil),
        ]),
        staged: [], commits: [])
    #expect(one.targets.map(\.subject) == [""], "a target the log did not name is still listed")
    #expect(one.confirmTitle == "Fix Up 1 Hunk")
    #expect(one.summary == "1 staged hunk will be folded into 1 earlier commit.")
}

@Test func fixUpIsBlockedByConflictsAnOperationInProgressAndAnEmptyIndex() {
    let row = WorkingChanges.Row(side: .staged, path: "a.txt", state: .modified)
    let conflict = WorkingChanges.Row(side: .conflicted, path: "c.txt", state: .conflicted)
    func whereAmI(rebase: Bool = false, merge: Bool = false) -> WhereAmI {
        WhereAmI(
            branch: "main", upstream: nil, ahead: nil, behind: nil,
            isMidRebase: rebase, isMidMerge: merge, isMidCherryPick: false,
            isMidRevert: false, stashCount: 0, untrackedCount: 0, unstagedCount: 0,
            stagedCount: 0, hasConflicts: false, conflictCount: 0,
            headOID: "a1b2c3d", rawHead: "a1b2c3d")
    }
    let ready = WorkingChanges(staged: [row], unstaged: [], conflicted: [])
    #expect(ready.absorbBlockedReason(whereAmI: whereAmI()) == nil)
    #expect(WorkingChanges(staged: [row], unstaged: [], conflicted: [conflict])
        .absorbBlockedReason(whereAmI: whereAmI()) == "Resolve the conflicted files first")
    #expect(ready.absorbBlockedReason(whereAmI: whereAmI(rebase: true)) == "Finish or abort the rebase first")
    #expect(ready.absorbBlockedReason(whereAmI: whereAmI(merge: true)) == "Finish or abort the merge first")
    #expect(WorkingChanges(staged: [], unstaged: [row], conflicted: [])
        .absorbBlockedReason(whereAmI: whereAmI()) == "Stage the changes to fold into earlier commits")
}

@Test func fixUpHasItsOwnProgressLabelAlertTitleAndUndoTitle() {
    #expect(WorkingChange.absorb.progressLabel == "Fixing up…")
    let refusal = GitProcess.Failure.exited(code: 1, stderr: "hook said no\n", arguments: ["rebase"])
    #expect(WorkingChange.absorb.failure(for: refusal).title == "Couldn’t Fix Up")
    #expect(WorkingChange.absorb.failure(for: refusal).message == "hook said no")
    #expect(JournalMenuTitles.undo(operation: "absorb") == "Undo Absorb")
}

/// `c1 → c2 → c3`, all editing `f.txt`; line 4 last touched by c2, line 12
/// by c3 — far enough apart that each staged line blames to one commit.
@Test func theLoaderPreviewsWithoutTouchingTheRepositoryAndPerformFoldsEachHunk() async throws {
    var repo = try FixtureRepository()
    defer { repo.destroy() }
    try repo.build([
        .init("c1", files: ["f.txt": "l1\nl2\nl3\nl4\nl5\nl6\nl7\nl8\nl9\nl10\nl11\nl12\n"]),
        .init("c2", files: ["f.txt": "l1\nl2\nl3\nL4\nl5\nl6\nl7\nl8\nl9\nl10\nl11\nl12\n"]),
        .init("c3", files: ["f.txt": "l1\nl2\nl3\nL4\nl5\nl6\nl7\nl8\nl9\nl10\nl11\nL12\n"]),
    ])
    let path = repo.url.path
    let c2 = try #require(repo.oids["c2"])
    let c3 = try #require(repo.oids["c3"])
    try repo.writeUntracked([
        "f.txt": "l1\nl2\nl3\nM4\nl5\nl6\nl7\nl8\nl9\nl10\nl11\nM12\n",
        "n.txt": "new\n",
    ])
    try await git.run(["add", "-A"], workingDirectory: path)
    let head = try repo.revParse("HEAD")

    let preview = try await loadAbsorbPreview(at: path)
    #expect(preview.targets.map(\.id) == [c3, c2], "newest first")
    #expect(preview.targets.map(\.subject) == ["c3", "c2"])
    #expect(preview.targets.map { $0.hunks.map(\.path) } == [["f.txt"], ["f.txt"]])
    #expect(preview.targets.allSatisfy { $0.hunks.allSatisfy { $0.header.hasPrefix("@@ -") } })
    #expect(preview.leftStaged.map(\.hunk.path) == ["n.txt"])
    #expect(try repo.revParse("HEAD") == head, "the preview rewrote nothing")
    #expect(try await git.run(["diff", "--cached", "--name-only"], workingDirectory: path).lines
            == ["f.txt", "n.txt"], "the preview kept the index")

    try await performWorkingChange(.absorb, at: path)
    #expect(try await git.run(["log", "--format=%s"], workingDirectory: path).lines == ["c3", "c2", "c1"])
    #expect(try await git.run(["show", "HEAD~1:f.txt"], workingDirectory: path).text
            == "l1\nl2\nl3\nM4\nl5\nl6\nl7\nl8\nl9\nl10\nl11\nl12\n", "line 4 went into c2")
    #expect(try await git.run(["show", "HEAD:f.txt"], workingDirectory: path).text
            == "l1\nl2\nl3\nM4\nl5\nl6\nl7\nl8\nl9\nl10\nl11\nM12\n", "line 12 went into c3")
    #expect(try await git.run(["diff", "--cached", "--name-only"], workingDirectory: path).lines
            == ["n.txt"], "the hunk with no target stays staged")
}
