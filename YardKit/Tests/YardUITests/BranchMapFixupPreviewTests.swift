// BranchMapFixupPreviewTests.swift — the fixup preview (#0626)
//
// Which commits Fixup with Parent gives new ids -- the same set
// `Rewrite.fixup` copies (`rev-list --ancestry-path commit..HEAD`) -- and
// where the bracket and rings go.

import CoreGraphics
import Testing
import YardUI

/// A history as oid → parents, newest last in each chain.
private func plan(_ commit: String, head: String?, _ graph: [String: [String]])
    -> BranchMapFixupPreview.Plan? {
    BranchMapFixupPreview.plan(commit: commit, head: head, parents: { graph[$0] })
}

/// The fixture's `stack`: one ← two ← split ← tip, on `root`.
private let stack: [String: [String]] = [
    "root": [], "one": ["root"], "two": ["one"], "split": ["two"], "tip": ["split"],
]

@Test func foldingTwoBelowTheTipRewritesItsParentAndEveryCommitAbove() throws {
    let result = try #require(plan("two", head: "tip", stack))
    #expect(result.commit == "two")
    #expect(result.parent == "one")
    #expect(result.rewritten == ["split", "tip"])
}

@Test func foldingTheTipRewritesNothingAboveIt() throws {
    let result = try #require(plan("tip", head: "tip", stack))
    #expect(result.parent == "split")
    #expect(result.rewritten.isEmpty)
}

@Test func aMergeAboveIsRewrittenButItsOtherSideIsNot() throws {
    // root ← c ← x ← m, and m's second parent s forks from root, below c.
    let graph: [String: [String]] = ["root": [], "c": ["root"], "x": ["c"], "s": ["root"], "m": ["x", "s"]]
    let result = try #require(plan("c", head: "m", graph))
    #expect(result.rewritten == ["x", "m"])
}

@Test func aSideBranchForkedAboveTheCommitAndMergedBackIsRewritten() throws {
    // root ← c ← a ← b, a ← s, m = merge(b, s): s descends from c too.
    let graph: [String: [String]] = [
        "root": [], "c": ["root"], "a": ["c"], "b": ["a"], "s": ["a"], "m": ["b", "s"],
    ]
    let result = try #require(plan("c", head: "m", graph))
    #expect(result.rewritten == ["a", "b", "s", "m"])
}

@Test func aMergeThatReachesTheCommitOnlyThroughItsSecondParentIsRewritten() throws {
    // root ← c ← x; s forks from root; m = merge(s, x): only m's second
    // parent descends from c, and `--ancestry-path` still copies m.
    let graph: [String: [String]] = ["root": [], "c": ["root"], "x": ["c"], "s": ["root"], "m": ["s", "x"]]
    let result = try #require(plan("c", head: "m", graph))
    #expect(result.rewritten == ["x", "m"])
}

@Test func aCommitOffHeadsHistoryHasNoPreview() {
    // `other` forks from one; HEAD (tip) never reaches it.
    var graph = stack
    graph["other"] = ["one"]
    #expect(plan("other", head: "tip", graph) == nil)
}

@Test func aRootAMergeAndADetachedMapHaveNoPreview() {
    #expect(plan("root", head: "tip", stack) == nil)
    let merged: [String: [String]] = ["root": [], "a": ["root"], "b": ["root"], "m": ["a", "b"]]
    #expect(plan("m", head: "m", merged) == nil)
    #expect(plan("two", head: nil, stack) == nil)
}

@Test func aCommitBeyondTheLoadedHistoryHasNoPreview() {
    // HEAD's chain stops at split: two's row is loaded but split's parent is not.
    let partial: [String: [String]] = ["two": ["one"], "split": ["gone"], "tip": ["split"]]
    #expect(plan("two", head: "tip", partial) == nil)
}

@Test func theBracketJoinsTheCommitToItsParentLeftOfTheirLane() throws {
    let result = try #require(plan("two", head: "tip", stack))
    let nodes: [String: BranchMapLayout.Point] = [
        "tip": .init(lane: 0, row: 0), "split": .init(lane: 0, row: 1),
        "two": .init(lane: 0, row: 2), "one": .init(lane: 0, row: 3),
    ]
    let marks = try #require(BranchMapFixupPreview.marks(result, nodes: nodes))
    let x = BranchMapGeometry.x(lane: 0)
    let spine = x - BranchMapFixupPreview.spineInset
    let arm = x - BranchMapFixupPreview.armGap
    #expect(marks.bracket == [
        CGPoint(x: arm, y: BranchMapGeometry.y(row: 2)), CGPoint(x: spine, y: BranchMapGeometry.y(row: 2)),
        CGPoint(x: spine, y: BranchMapGeometry.y(row: 3)), CGPoint(x: arm, y: BranchMapGeometry.y(row: 3)),
    ])
    #expect(marks.rings.map(\.oid) == ["tip", "split"])
    #expect(marks.rings.map(\.center) == [
        BranchMapGeometry.point(.init(lane: 0, row: 0)), BranchMapGeometry.point(.init(lane: 0, row: 1)),
    ])
}

@Test func theSpineRunsLeftOfTheLeftmostOfTheTwoNodes() throws {
    let result = BranchMapFixupPreview.Plan(commit: "c", parent: "p", rewritten: [])
    let nodes: [String: BranchMapLayout.Point] = ["c": .init(lane: 2, row: 0), "p": .init(lane: 1, row: 4)]
    let marks = try #require(BranchMapFixupPreview.marks(result, nodes: nodes))
    #expect(marks.bracket[1].x == BranchMapGeometry.x(lane: 1) - BranchMapFixupPreview.spineInset)
    #expect(marks.bracket[0].x == BranchMapGeometry.x(lane: 2) - BranchMapFixupPreview.armGap)
    #expect(marks.bracket[3].x == BranchMapGeometry.x(lane: 1) - BranchMapFixupPreview.armGap)
}

@Test func aParentOffTheMapDrawsNoPreviewAndAnUnplacedRewriteGetsNoRing() throws {
    let result = BranchMapFixupPreview.Plan(commit: "c", parent: "p", rewritten: ["a", "folded"])
    #expect(BranchMapFixupPreview.marks(result, nodes: ["c": .init(lane: 0, row: 1)]) == nil)
    let marks = try #require(BranchMapFixupPreview.marks(result, nodes: [
        "a": .init(lane: 0, row: 0), "c": .init(lane: 0, row: 1), "p": .init(lane: 0, row: 2),
    ]))
    #expect(marks.rings.map(\.oid) == ["a"])
}

@Test func theBracketLabelCountsTheCommitsThatGetNewIDs() {
    #expect(BranchMapFixupPreview.bracketLabel(commit: "stack two", parent: "stack one", rewrittenCount: 2)
        == "Fixup preview: “stack two” folds into “stack one”; 2 commits above get new IDs")
    #expect(BranchMapFixupPreview.bracketLabel(commit: "a", parent: "b", rewrittenCount: 1)
        == "Fixup preview: “a” folds into “b”; 1 commit above gets a new ID")
}
