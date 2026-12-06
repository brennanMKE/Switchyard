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
