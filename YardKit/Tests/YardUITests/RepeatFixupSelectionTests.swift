// RepeatFixupSelectionTests.swift — #0616 (umbrella #0612)
//
// After Fixup with Parent the folded commit is the selection, and Fixup is
// enabled on it, so the same key folds the next "wip" commit (Brennan's
// habit, #0601). `ContentView.run` selects `RewriteSelection.oid(after:…)`
// on the refreshed rows; the bubble and bare F enable Fixup from
// `BranchMapBubbleActions.items` on that selection's `CommitActionRules`.

import Testing
import YardGit
@testable import YardUI

/// `HEAD` on `stack` after one fold: "f" is "wip three" folded into "wip
/// two"; then "wip one", the good commit, and the base it branched from.
private let foldedOnce = LaneAssigner.assign([
    GraphNode(oid: "base", parents: []),
    GraphNode(oid: "good", parents: ["base"]),
    GraphNode(oid: "wip1", parents: ["good"]),
    GraphNode(oid: "f", parents: ["wip1"]),
])

private func fixupEnabled(chainIndex: Int?) -> Bool {
    let states = CommitActionRules.states(for: CommitActionContext(
        oid: "x", isMerge: false, isRoot: false, chainIndex: chainIndex, parentIsRoot: false,
        parentIsMerge: false, mergeAbove: false, branchName: "stack", hasStagedChanges: false,
        operationInProgress: nil, isBusy: false))
    return BranchMapBubbleActions.items(states, quickView: false)
        .contains { $0.kind == .commit(.fixupIntoParent) && $0.isEnabled }
}

@Test func afterFixingUpTheTipTheFoldedCommitIsSelected() {
    let selected = RewriteSelection.oid(after: .fixupIntoParent, from: 0, rows: foldedOnce, newHead: "f")
    #expect(selected == "f")
}

@Test func afterFixingUpBelowTheTipTheFoldedCommitIsSelected() {
    // "wip two" (index 1) folded into "wip one": "wip three" is rewritten on
    // top, the folded commit "f2" keeps index 1.
    let rows = LaneAssigner.assign([
        GraphNode(oid: "base", parents: []),
        GraphNode(oid: "good", parents: ["base"]),
        GraphNode(oid: "f2", parents: ["good"]),
        GraphNode(oid: "wip3", parents: ["f2"]),
    ])
    #expect(RewriteSelection.oid(after: .fixupIntoParent, from: 1, rows: rows, newHead: "wip3") == "f2")
}

@Test func theFoldedSelectionCanBeFixedUpAgain() throws {
    let selected = try #require(
        RewriteSelection.oid(after: .fixupIntoParent, from: 0, rows: foldedOnce, newHead: "f"))
    let index = FirstParentChain.oids(in: foldedOnce, from: "f").firstIndex(of: selected)
    #expect(index == 0)
    #expect(fixupEnabled(chainIndex: index), "F would do nothing on the folded commit")
}
