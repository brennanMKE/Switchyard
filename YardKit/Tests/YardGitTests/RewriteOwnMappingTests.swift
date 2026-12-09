// RewriteOwnMappingTests.swift — Switchyard's own rewrites record the
// old→new mapping rewrite-diff reads (#0715)

import Foundation
import Testing
@testable import YardGit

private let hermetic = ["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_SYSTEM": "/dev/null"]

/// `c1 → c2 → c3` on `main`: c2 adds g.txt, c3 rewrites line 3 of f.txt —
/// disjoint changes, so every replay below applies cleanly.
private func linearFixture() throws -> (repo: FixtureRepository, c1: String, c2: String, c3: String) {
    var repo = try FixtureRepository()
    try repo.build([
        .init("c1", files: ["f.txt": "a1\na2\na3\na4\na5\n"]),
        .init("c2", files: ["f.txt": "a1\na2\na3\na4\na5\n", "g.txt": "g1\ng2\n"]),
        .init("c3", files: ["f.txt": "a1\na2\nA3\na4\na5\n", "g.txt": "g1\ng2\n"]),
    ])
    return (repo, try #require(repo.oids["c1"]), try #require(repo.oids["c2"]),
            try #require(repo.oids["c3"]))
}

@Test func aRewordWithDescendantsRecordsAMappingRewriteDiffServes() throws {
    let (repo, c1, c2, c3) = try linearFixture()
    defer { repo.destroy() }

    let result = try Rewrite.reword(
        commit: c2, message: "rewritten subject", at: repo.url.path, extraEnvironment: hermetic)
    let entryID = try #require(result.entryID, "a reword reports the journal entry it wrote")

    let diff = try RewriteDiff.run(entryID: entryID, at: repo.url.path, extraEnvironment: hermetic)

    #expect(diff.entryID == entryID)
    #expect(diff.source == .own)
    #expect(diff.rewriteSource == "reword")
    #expect(diff.ranges.base == c1, "the base is the reworded commit's parent")
    #expect(diff.ranges.oldTip == c3, "the old tip is the pre-rewrite branch tip")
    #expect(diff.ranges.newTip == result.head, "the new tip is the rewritten branch tip")
    // c2 → c2' changed only its message: modified. c3 → c3' replayed the same
    // patch with the same message: identical.
    #expect(diff.rows.map(\.status) == [.modified, .identical])
    #expect(diff.rows.first?.old?.oid == String(c2.prefix(7)))
    #expect(diff.rows.last?.old?.oid == String(c3.prefix(7)))
}

@Test func aRewordOfTheTipRecordsTheSinglePair() throws {
    let (repo, c1, _, c3) = try linearFixture()
    defer { repo.destroy() }

    let result = try Rewrite.reword(
        commit: c3, message: "new tip subject", at: repo.url.path, extraEnvironment: hermetic)
    let entryID = try #require(result.entryID)

    let diff = try RewriteDiff.run(entryID: entryID, at: repo.url.path, extraEnvironment: hermetic)

    #expect(diff.ranges.base != c1, "the base is c3's parent, not c1")
    #expect(diff.ranges.oldTip == c3)
    #expect(diff.ranges.newTip == result.head)
    #expect(diff.rows.map(\.status) == [.modified])
}

@Test func aRewriteResultWithAnEntryEncodesBothWireKeys() throws {
    let entryID = JournalEntryID.generate()
    let value = Rewrite.Result(head: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", entryID: entryID)
    let encoder = JSONEncoder()
    encoder.outputFormatting.insert(.sortedKeys)
    let object = try #require(
        try JSONSerialization.jsonObject(with: try encoder.encode(value)) as? [String: Any])
    #expect(Set(object.keys) == ["head", "entryID"])
    #expect(object["entryID"] as? String == entryID.string)
}

// MARK: - #0727: split, squash, fixup, amend and absorb

/// The pairs an entry stores, read straight off its journal metadata —
/// `[old, new]`, in the order they were attached.
private func storedPairs(_ id: JournalEntryID, in repo: FixtureRepository) throws -> [[String]] {
    let context = try WorktreeContext.resolve(path: repo.url.path)
    let metadata = try JournalEntryMetadata(
        serialized: try JournalAnchor.metadata(for: id, in: context))
    return try #require(metadata.rewrite, "the entry stores a rewrite mapping")
        .rewrites.map { [$0.oldOid, $0.newOid] }
}

/// `c1 → c2 → c3 → c4`: c2 adds g.txt, c3 rewrites line 3 of f.txt, c4 adds
/// h.txt — disjoint changes, so every replay applies cleanly.
private func fourCommitFixture() throws -> (repo: FixtureRepository, oids: [String]) {
    var repo = try FixtureRepository()
    try repo.build([
        .init("c1", files: ["f.txt": "a1\na2\na3\na4\na5\n"]),
        .init("c2", files: ["f.txt": "a1\na2\na3\na4\na5\n", "g.txt": "g1\n"]),
        .init("c3", files: ["f.txt": "a1\na2\nA3\na4\na5\n", "g.txt": "g1\n"]),
        .init("c4", files: ["f.txt": "a1\na2\nA3\na4\na5\n", "g.txt": "g1\n", "h.txt": "h1\n"]),
    ])
    let oids = try ["c1", "c2", "c3", "c4"].map { try #require(repo.oids[$0]) }
    return (repo, oids)
}

@Test func aSplitRecordsOneOldCommitAsTwoNewOnesPlusItsReplayedDescendant() throws {
    // c1 → c2 (two hunks on f.txt) → c3 (adds g.txt); split c2.
    var repo = try FixtureRepository()
    defer { repo.destroy() }
    try repo.build([
        .init("c1", files: ["f.txt": "l1\nl2\nl3\nl4\nl5\nl6\nl7\nl8\nl9\nl10\nl11\nl12\nl13\nl14\n"]),
        .init("c2", files: ["f.txt": "l1\nl2\nT3\nl4\nl5\nl6\nl7\nl8\nl9\nl10\nl11\nT12\nl13\nl14\n"]),
        .init("c3", files: ["f.txt": "l1\nl2\nT3\nl4\nl5\nl6\nl7\nl8\nl9\nl10\nl11\nT12\nl13\nl14\n",
                            "g.txt": "g1\n"]),
    ])
    let c1 = try #require(repo.oids["c1"])
    let c2 = try #require(repo.oids["c2"])
    let c3 = try #require(repo.oids["c3"])
    let hunk = try #require(
        try commitDiff(at: repo.url.path, revision: c2).flatMap(\.hunks).first { $0.body.contains("+T3") })

    let result = try Split.run(
        commit: c2, hunkID: hunk.id, first: "first half", second: "second half",
        at: repo.url.path, extraEnvironment: hermetic)
    let entryID = try #require(result.entryID, "a split reports the journal entry it wrote")

    let head = try repo.revParse("HEAD")
    #expect(try repo.revParse("HEAD~1") == result.second)
    #expect(try repo.revParse("HEAD~2") == result.first)
    #expect(try storedPairs(entryID, in: repo) == [[c2, result.first], [c2, result.second], [c3, head]])

    let diff = try RewriteDiff.run(entryID: entryID, at: repo.url.path, extraEnvironment: hermetic)
    #expect(diff.source == .own)
    #expect(diff.rewriteSource == "split")
    #expect(diff.ranges.base == c1)
    #expect(diff.ranges.oldTip == c3)
    #expect(diff.ranges.newTip == head)
    #expect(diff.rows.map(\.status).contains(.identical), "the replayed c3 is unchanged")
}

@Test func aSquashRecordsTwoOldCommitsAsOneNew() throws {
    let (repo, c1, c2, c3) = try linearFixture()
    defer { repo.destroy() }

    let result = try Squash.run(message: "folded\n", at: repo.url.path, extraEnvironment: hermetic)
    let entryID = try #require(result.entryID, "a squash reports the journal entry it wrote")

    #expect(try repo.revParse("HEAD") == result.head)
    #expect(try repo.revParse("HEAD~1") == c1)
    #expect(try storedPairs(entryID, in: repo) == [[c2, result.head], [c3, result.head]])

    let diff = try RewriteDiff.run(entryID: entryID, at: repo.url.path, extraEnvironment: hermetic)
    #expect(diff.source == .own)
    #expect(diff.rewriteSource == "squash")
    #expect(diff.ranges.base == c1)
    #expect(diff.ranges.oldTip == c3)
    #expect(diff.ranges.newTip == result.head)
}

@Test func aFixupRecordsTheFoldAndItsCopiedDescendant() throws {
    let (repo, oids) = try fourCommitFixture()
    defer { repo.destroy() }
    let (c1, c2, c3, c4) = (oids[0], oids[1], oids[2], oids[3])

    let result = try Rewrite.fixup(commit: c3, at: repo.url.path, extraEnvironment: hermetic)
    let entryID = try #require(result.entryID, "a fixup reports the journal entry it wrote")

    let folded = try repo.revParse("HEAD~1")
    #expect(try repo.revParse("HEAD") == result.head)
    #expect(try repo.revParse("HEAD~2") == c1)
    #expect(try storedPairs(entryID, in: repo) == [[c2, folded], [c3, folded], [c4, result.head]])

    let diff = try RewriteDiff.run(entryID: entryID, at: repo.url.path, extraEnvironment: hermetic)
    #expect(diff.source == .own)
    #expect(diff.rewriteSource == "fixup")
    #expect(diff.ranges.base == c1)
    #expect(diff.ranges.oldTip == c4)
    #expect(diff.ranges.newTip == result.head)
}

@Test func anAmendRecordsTheOldHeadAsTheAmendedCommit() throws {
    let (repo, _, c2, c3) = try linearFixture()
    defer { repo.destroy() }

    let result = try AmendHead.run(message: "c3, amended", at: repo.url.path, extraEnvironment: hermetic)
    let entryID = try #require(result.entryID, "an amend reports the journal entry it wrote")

    #expect(try repo.revParse("HEAD") == result.oid)
    #expect(try storedPairs(entryID, in: repo) == [[c3, result.oid]])

    let diff = try RewriteDiff.run(entryID: entryID, at: repo.url.path, extraEnvironment: hermetic)
    #expect(diff.source == .own)
    #expect(diff.rewriteSource == "amend")
    #expect(diff.ranges.base == c2)
    #expect(diff.ranges.oldTip == c3)
    #expect(diff.ranges.newTip == result.oid)
    #expect(diff.rows.map(\.status) == [.modified])
}

@Test func anAbsorbRecordsEveryRebasedCommitAndNoFixupCommit() throws {
    // c1 → c2 (line 4) → c3 (line 12); a staged change to line 4 absorbs
    // into c2, and c3 is replayed above it.
    var repo = try FixtureRepository()
    defer { repo.destroy() }
    try repo.build([
        .init("c1", files: ["f.txt": "l1\nl2\nl3\nl4\nl5\nl6\nl7\nl8\nl9\nl10\nl11\nl12\n"]),
        .init("c2", files: ["f.txt": "l1\nl2\nl3\nL4\nl5\nl6\nl7\nl8\nl9\nl10\nl11\nl12\n"]),
        .init("c3", files: ["f.txt": "l1\nl2\nl3\nL4\nl5\nl6\nl7\nl8\nl9\nl10\nl11\nL12\n"]),
    ])
    let c1 = try #require(repo.oids["c1"])
    let c2 = try #require(repo.oids["c2"])
    let c3 = try #require(repo.oids["c3"])
    try repo.writeUntracked(["f.txt": "l1\nl2\nl3\nM4\nl5\nl6\nl7\nl8\nl9\nl10\nl11\nL12\n"])
    try GitProcess().run(["add", "-A"], workingDirectory: repo.url.path)

    let result = try Absorb.run(at: repo.url.path, extraEnvironment: hermetic)
    let entryID = try #require(result.entryID, "an absorb reports the journal entry it wrote")
    let head = try #require(result.head)

    #expect(try repo.revParse("HEAD~2") == c1, "two commits above c1, no fixup! left over")
    let newC2 = try repo.revParse("HEAD~1")
    #expect(try storedPairs(entryID, in: repo) == [[c2, newC2], [c3, head]])

    let diff = try RewriteDiff.run(entryID: entryID, at: repo.url.path, extraEnvironment: hermetic)
    #expect(diff.source == .own)
    #expect(diff.rewriteSource == "absorb")
    #expect(diff.ranges.base == c1)
    #expect(diff.ranges.oldTip == c3)
    #expect(diff.ranges.newTip == head)
}
