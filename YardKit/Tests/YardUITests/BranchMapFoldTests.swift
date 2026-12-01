// BranchMapFoldTests.swift — the branch map's "⋯ N" folds (#0427)
//
// Same idiom as BranchMapLayoutTests: public-API import, hand-written DAGs
// in topological order.

import Testing
import YardGit
import YardUI

private func foldRow(_ oid: String, _ parents: String...) -> GraphRow {
    GraphRow(oid: oid, parents: parents, lane: 0, parentLanes: parents.map { _ in 0 })
}

/// main: m0 -> m1 -> ... -> m9 (m9 the root commit), `head` its tip.
private func mainLine(_ count: Int = 10) -> [GraphRow] {
    (0..<count).map { index in
        index == count - 1 ? foldRow("m\(index)") : foldRow("m\(index)", "m\(index + 1)")
    }
}

private func foldRefs(_ entries: (String, String)...) -> RefSnapshot {
    RefSnapshot(
        head: .symbolic(target: "refs/heads/main"),
        refs: [RefSnapshot.Entry(name: "refs/heads/main", oid: "m0")]
            + entries.map { RefSnapshot.Entry(name: "refs/heads/\($0.0)", oid: $0.1) })
}

private func point(_ lane: Int, _ row: Int) -> BranchMapLayout.Point {
    BranchMapLayout.Point(lane: lane, row: row)
}

@Test func aQuietRunBetweenForkPointsFoldsIntoOneRow() throws {
    // feature forks at m6. m1-m5 are quiet (5 commits): one fold on row 1,
    // then m6 on row 2 and the root tail m7-m9 (3 commits) folds on row 3.
    let rows = [foldRow("f1", "m6")] + mainLine()
    let layout = BranchMapLayout.make(rows: rows, refs: foldRefs(("feature", "f1")))
    #expect(layout.folds == [
        BranchMapLayout.Fold(lane: 0, row: 1, oids: ["m1", "m2", "m3", "m4", "m5"]),
        BranchMapLayout.Fold(lane: 0, row: 3, oids: ["m7", "m8", "m9"]),
    ])
    #expect(layout.nodes.map(\.oid) == ["f1", "m0", "m6"])
    #expect(layout.nodes.map(\.point) == [point(1, 0), point(0, 0), point(0, 2)])
    #expect(layout.rowCount == 4)
    #expect(layout.edges.contains(BranchMapLayout.Edge(kind: .fork, from: point(1, 0), to: point(0, 2))))
}

@Test func aRunShorterThanThreeDoesNotFold() throws {
    // Forks at m3 and m6 leave m1-m2 and m4-m5 quiet: two commits each.
    let rows = [foldRow("a1", "m3"), foldRow("b1", "m6")] + mainLine(8)
    let layout = BranchMapLayout.make(rows: rows, refs: foldRefs(("a", "a1"), ("b", "b1")))
    #expect(layout.folds.isEmpty)
    #expect(layout.nodes.count == 10)
}

@Test func aBranchKeepsItsTipAndLastCommitAndFoldsItsMiddle() throws {
    // feature: f0 (tip) -> f1 .. f4 -> f5 (last) -> m1.
    let rows = (0...5).map { $0 == 5 ? foldRow("f5", "m1") : foldRow("f\($0)", "f\($0 + 1)") } + mainLine(3)
    let layout = BranchMapLayout.make(rows: rows, refs: foldRefs(("feature", "f0")))
    #expect(layout.folds == [BranchMapLayout.Fold(lane: 1, row: 1, oids: ["f1", "f2", "f3", "f4"])])
    #expect(layout.nodes.filter { $0.lane == 1 }.map(\.oid) == ["f0", "f5"])
    #expect(layout.nodes.first { $0.oid == "f5" }?.row == 2)
    #expect(layout.nodes.first { $0.oid == "m1" }?.row == 3)
}

@Test func anExpandedFoldShowsItsCommitsAndOthersStayFolded() throws {
    let rows = [foldRow("f1", "m6")] + mainLine()
    let refs = foldRefs(("feature", "f1"))
    let layout = BranchMapLayout.make(rows: rows, refs: refs, expandedFolds: ["m1"])
    #expect(layout.folds.map(\.key) == ["m7"])
    #expect(layout.nodes.first { $0.oid == "m5" }?.point == point(0, 5))
    #expect(layout.nodes.first { $0.oid == "m6" }?.point == point(0, 6))
    #expect(layout.rowCount == 8)
}

// MARK: - #0609: the selection's neighbours and unpushed commits never fold

@Test func anUnfoldedCommitSplitsItsRun() throws {
    // Without `unfolded`, m1-m5 fold (aQuietRunBetweenForkPointsFoldsIntoOneRow).
    // Keeping m3 leaves m1-m2 and m4-m5: two commits each, so nothing on
    // that stretch folds; the root tail m7-m9 still does.
    let rows = [foldRow("f1", "m6")] + mainLine()
    let layout = BranchMapLayout.make(rows: rows, refs: foldRefs(("feature", "f1")), unfolded: ["m3"])
    #expect(layout.folds == [BranchMapLayout.Fold(lane: 0, row: 7, oids: ["m7", "m8", "m9"])])
    #expect(layout.nodes.map(\.oid) == ["f1", "m0", "m1", "m2", "m3", "m4", "m5", "m6"])
}

@Test func theSelectionItsFirstParentAndItsFirstChildAreUnfolded() throws {
    // c1, c2 and the merge m2 all have m3 as first parent; m2's second
    // parent x1 is not m2's first parent, so selecting x1 does not pin m2
    // and selecting m3 does not pin x1.
    let rows = [
        foldRow("c1", "m3"), foldRow("c2", "m3"), foldRow("m2", "m3", "x1"), foldRow("x1", "m4"),
        foldRow("m3", "m4"), foldRow("m4"),
    ]
    let unfolded = BranchMapLayout.unfoldedCommits(
        rows: rows, selected: "m3", headOid: nil, upstream: nil, refs: nil)
    #expect(unfolded == ["m3", "m4", "c1", "c2", "m2"])
    #expect(BranchMapLayout.unfoldedCommits(
        rows: rows, selected: "x1", headOid: nil, upstream: nil, refs: nil) == ["x1", "m4"])
    #expect(BranchMapLayout.unfoldedCommits(
        rows: rows, selected: "gone", headOid: nil, upstream: nil, refs: nil).isEmpty)
}

@Test func selectingTheCommitAboveAFoldShowsTheFoldsNewestCommit() throws {
    // m6 is a fork point; selecting it pins its first parent m7 (the
    // newest commit of the root tail's fold m7-m9, leaving a run of two that
    // does not fold) and its first-parent children f1 and m5 (so m1-m5's
    // fold shrinks to m1-m4).
    let rows = [foldRow("f1", "m6")] + mainLine()
    let refs = foldRefs(("feature", "f1"))
    let unfolded = BranchMapLayout.unfoldedCommits(
        rows: rows, selected: "m6", headOid: "m0", upstream: nil, refs: refs)
    let layout = BranchMapLayout.make(rows: rows, refs: refs, unfolded: unfolded)
    #expect(unfolded == ["m6", "m7", "m5", "f1"])
    #expect(layout.folds.map(\.oids) == [["m1", "m2", "m3", "m4"]])
    #expect(layout.nodes.contains { $0.oid == "m7" })
    #expect(!layout.folds.contains { $0.oids.contains("m7") })
}

@Test func theCurrentBranchAboveItsUpstreamIsUnfolded() throws {
    // main is m0; origin/main is m5. m0-m4 are unpushed and stay; m5-m9
    // (pushed, quiet, the root's tail) still fold.
    let rows = mainLine()
    let refs = RefSnapshot(
        head: .symbolic(target: "refs/heads/main"),
        refs: [
            RefSnapshot.Entry(name: "refs/heads/main", oid: "m0"),
            RefSnapshot.Entry(name: "refs/remotes/origin/main", oid: "m5"),
        ])
    let unfolded = BranchMapLayout.unfoldedCommits(
        rows: rows, selected: nil, headOid: "m0", upstream: "origin/main", refs: refs)
    #expect(unfolded == ["m0", "m1", "m2", "m3", "m4"])
    let layout = BranchMapLayout.make(rows: rows, refs: refs, unfolded: unfolded)
    #expect(!layout.folds.contains { !$0.oids.filter(unfolded.contains).isEmpty })
    #expect(layout.folds.map(\.oids) == [["m5", "m6", "m7", "m8", "m9"]])
}

@Test func anUpstreamOutsideTheLoadedRowsOrUnsetPinsNothing() throws {
    let rows = mainLine()
    let refs = RefSnapshot(
        head: .symbolic(target: "refs/heads/main"),
        refs: [
            RefSnapshot.Entry(name: "refs/heads/main", oid: "m0"),
            RefSnapshot.Entry(name: "refs/remotes/origin/main", oid: "not-loaded"),
        ])
    #expect(BranchMapLayout.unfoldedCommits(
        rows: rows, selected: nil, headOid: "m0", upstream: "origin/main", refs: refs).isEmpty)
    #expect(BranchMapLayout.unfoldedCommits(
        rows: rows, selected: nil, headOid: "m0", upstream: nil, refs: refs).isEmpty)
    #expect(BranchMapLayout.unfoldedCommits(
        rows: rows, selected: nil, headOid: "m0", upstream: "origin/gone", refs: refs).isEmpty)
}
