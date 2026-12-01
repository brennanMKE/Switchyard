// BranchMapHeaderTests.swift — #0611: the map's lane labels, lane colours
// and remote-only lanes. Palette indices are FNV-1a's (BranchColorsTests
// pins `main` at 6): `fix` is also 6; `topic`, `release` and `docs` are 2.

import SwiftUI
import Testing
import YardUI

private func chip(_ name: String, _ kind: RefChip.Kind = .localBranch, head: Bool = false) -> RefChip {
    RefChip(name: name, kind: kind, isHead: head)
}

private func header(_ lane: Int, _ chips: [RefChip], context: Bool = false) -> BranchMapLayout.Header {
    BranchMapLayout.Header(
        lane: lane, tipOid: "tip\(lane)", chips: chips, isStub: false, parentLane: lane == 0 ? nil : 0,
        isContext: context)
}

private func layout(_ headers: [BranchMapLayout.Header]) -> BranchMapLayout {
    BranchMapLayout(headers: headers, nodes: [], edges: [], laneCount: headers.count, rowCount: 0)
}

// MARK: Colours

@Test func theKeysThisFileUsesHashWhereItSays() {
    #expect(BranchColor.index(forKey: "main") == 6)
    #expect(BranchColor.index(forKey: "fix") == 6)
    #expect(BranchColor.index(forKey: "topic") == 2)
    #expect(BranchColor.index(forKey: "release") == 2)
    #expect(BranchColor.index(forKey: "docs") == 2)
}

@Test func aLaneBesideItsOwnColourTakesTheNextOne() {
    #expect(BranchColor.laneIndices([6, 6]) == [6, 7])
    #expect(BranchColor.laneIndices([2, 2, 2]) == [2, 3, 2])
    #expect(BranchColor.laneIndices([9, 9]) == [9, 0])
    // A different neighbour leaves a lane its own colour.
    #expect(BranchColor.laneIndices([6, 2, 6]) == [6, 2, 6])
    // A grey lane between two alike constrains nothing.
    #expect(BranchColor.laneIndices([5, nil, 5]) == [5, nil, 5])
    #expect(BranchColor.laneIndices([]) == [])
}

@Test func adjacentLanesNeverShareAColour() {
    let count = BranchColor.palette.count
    for a in 0..<count {
        for b in 0..<count {
            for c in 0..<count {
                let lanes = BranchColor.laneIndices([a, b, c, b, a])
                for (left, right) in zip(lanes, lanes.dropFirst()) {
                    #expect(left != right, "\([a, b, c, b, a]) drew \(lanes)")
                }
            }
        }
    }
}

@Test func mapLanesNamingTheSameColourDrawDifferently() {
    let map = layout([
        header(0, [chip("main", head: true), chip("origin/main", .remoteBranch)]),
        header(1, [chip("fix")]),
        header(2, [chip("origin/topic", .remoteBranch)]),
        header(3, [chip("release")]),
        header(4, [chip("docs")], context: true),
        header(5, [chip("HEAD", .detachedHead, head: true)]),
    ])
    #expect(BranchMapLaneStyle.indices(map) == [6, 7, 2, 3, nil, nil])
    let colors = BranchMapLaneStyle.colors(map)
    #expect(colors == [
        BranchColor.palette[6], BranchColor.palette[7], BranchColor.palette[2], BranchColor.palette[3], .gray,
        .orange,
    ])
}

@Test func aMapWithNoRefsDrawsItsOneLaneSecondary() {
    let map = BranchMapLayout(headers: [], nodes: [], edges: [], laneCount: 1, rowCount: 3)
    #expect(BranchMapLaneStyle.colors(map) == [.secondary])
}

@Test func onlyLanesWhoseTipNoLocalBranchReachesAreDashed() {
    let map = layout([header(0, [chip("main")]), header(1, [chip("origin/topic", .remoteBranch)])])
    #expect(BranchMapLaneStyle.dashedLanes(map, localOids: ["tip0"]) == [1])
    #expect(BranchMapLaneStyle.dashedLanes(map, localOids: ["tip0", "tip1"]) == [])
    #expect(BranchMapLaneStyle.dashedLanes(map, localOids: nil) == [])
}

// MARK: Label text

@Test func aFoldedRemotePrintsOnlyItsRemote() {
    let chips = [chip("main", head: true), chip("origin/main", .remoteBranch)]
    #expect(BranchMapLabels.parts(chips).parts == [.init(name: "main", trailing: " · origin")])
    #expect(BranchMapLabels.title(chips) == "main · origin")
    #expect(BranchMapLabels.title(chips + [chip("upstream/main", .remoteBranch)]) == "main · origin, upstream")
}

@Test func aRemoteOnlyLaneDimsItsRemote() {
    let chips = [chip("origin/issue/0806", .remoteBranch)]
    #expect(BranchMapLabels.parts(chips).parts == [.init(leading: "origin/", name: "issue/0806")])
    #expect(BranchMapLabels.title(chips) == "origin/issue/0806")
}

@Test func aRemoteOfAnotherBranchPrintsWhole() {
    #expect(BranchMapLabels.title([chip("x"), chip("origin/y", .remoteBranch)]) == "x, origin/y")
}

@Test func eachRefNamePrintsOnce() {
    let chips = [chip("main", head: true), chip("origin/main", .remoteBranch), chip("fix")]
    let title = BranchMapLabels.title(chips)
    #expect(title == "main · origin, fix")
    #expect(title.components(separatedBy: "main").count == 2)
}

// MARK: Label placement

@Test func labelsDescendLeftToRightAndEndOnTheBottomLine() {
    let bottom = BranchMapLabelLayout.lineCount - 1
    for laneCount in 1...BranchMapLabelLayout.lineCount {
        let lines = (0..<laneCount).map { BranchMapLabelLayout.line(lane: $0, laneCount: laneCount) }
        #expect(lines.last == bottom, "\(laneCount) lanes: \(lines)")
        #expect(zip(lines, lines.dropFirst()).allSatisfy { $0 + 1 == $1 }, "\(laneCount) lanes: \(lines)")
    }
    #expect(BranchMapLabelLayout.line(lane: 0, laneCount: 3) == 5)
}

@Test func pastTheLastLineLabelsStartAgainAtTheTop() {
    let lines = (0..<10).map { BranchMapLabelLayout.line(lane: $0, laneCount: 10) }
    #expect(lines == [0, 1, 2, 3, 4, 5, 6, 7, 0, 1])
}

@Test func labelsSharingALineNeverOverlap() {
    // Lanes `lineCount` apart share a line; the earlier label's widest
    // extent ends before the later one's leader.
    let lanesApart = CGFloat(BranchMapLabelLayout.lineCount) * BranchMapGeometry.laneSpacing
    #expect(BranchMapLabelLayout.gap + BranchMapLabelLayout.maxWidth < lanesApart)
    // The last lane's label fits inside the content's trailing inset.
    #expect(BranchMapLabelLayout.gap + BranchMapLabelLayout.maxWidth <= BranchMapGeometry.trailingInset)
}

@Test func theLinesFitThePinnedHeader() {
    let bottom = BranchMapLabelLayout.y(line: BranchMapLabelLayout.lineCount - 1) + BranchMapLabelLayout.lineHeight
    #expect(bottom <= BranchMapGeometry.headerHeight)
    #expect(BranchMapLabelLayout.y(line: 0) == BranchMapLabelLayout.topInset)
}
