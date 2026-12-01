// BranchMapBubbleTests.swift — the selected commit's bubble (#0606)
//
// `import Foundation` because these compare `CGFloat`s (AGENTS.md Rule 8c).

import Foundation
import Testing
import YardGit
import YardUI

// MARK: - What the bubble prints

@Test func theBubblePrintsSubjectShortIdAuthorAndEachKindOfRef() {
    let entry = CommitLogEntry(
        oid: "0123456789abcdef0123456789abcdef01234567", parents: [], author: "Ada Lovelace",
        refs: "", signatureStatus: .noSig, message: "Teach the engine\n\nBody line.\n", trailers: [])
    let chips = [
        RefChip(name: "main", kind: .localBranch, isHead: true),
        RefChip(name: "topic", kind: .localBranch, isHead: false),
        RefChip(name: "origin/main", kind: .remoteBranch, isHead: false),
        RefChip(name: "v1.0", kind: .tag, isHead: false),
    ]
    let content = BranchMapBubbleContent(entry: entry, chips: chips)
    #expect(content.subject == "Teach the engine")
    #expect(content.shortOid == "0123456789ab")
    #expect(content.author == "Ada Lovelace")
    #expect(content.localRefs == ["main", "topic"])
    #expect(content.remoteRefs == ["origin/main"])
    #expect(content.tags == ["v1.0"])
}

@Test func aDetachedHeadIsALocalRef() {
    let entry = CommitLogEntry(
        oid: "0123456789abcdef0123456789abcdef01234567", parents: [], author: "A",
        refs: "HEAD", signatureStatus: .noSig, message: "s", trailers: [])
    let content = BranchMapBubbleContent(
        entry: entry, chips: [RefChip(name: "HEAD", kind: .detachedHead, isHead: true)])
    #expect(content.localRefs == ["HEAD"])
    #expect(content.remoteRefs.isEmpty && content.tags.isEmpty)
}

/// #0641: the author time, relative to `now`, abbreviated as File History
/// prints it; no time, no date.
@Test func theBubblePrintsTheAuthorDateRelativeToNow() {
    let entry = CommitLogEntry(
        oid: "0123456789abcdef0123456789abcdef01234567", parents: [], author: "A",
        refs: "", signatureStatus: .noSig, message: "s", trailers: [], authorTime: 1_700_000_000)
    let now = Date(timeIntervalSince1970: 1_700_000_000 + 3 * 86_400)
    let formatter = RelativeDateTimeFormatter()
    formatter.unitsStyle = .abbreviated
    let expected = formatter.localizedString(for: Date(timeIntervalSince1970: 1_700_000_000), relativeTo: now)
    #expect(expected.contains("3"))
    #expect(BranchMapBubbleContent(entry: entry, chips: [], now: now).date == expected)

    let undated = CommitLogEntry(
        oid: "0123456789abcdef0123456789abcdef01234567", parents: [], author: "A",
        refs: "", signatureStatus: .noSig, message: "s", trailers: [])
    #expect(BranchMapBubbleContent(entry: undated, chips: [], now: now).date == nil)
}

// MARK: - Where the bubble sits

/// A 600×400 viewport scrolled to (100, 50); the rows start under the
/// 120-pt pinned header, at y = 170.
private let visible = CGRect(x: 100, y: 50, width: 600, height: 400)
private let bubble = CGSize(width: BranchMapBubbleLayout.width, height: 80)

/// The node's selection ring plus its 22-pt target, which the bubble must
/// never overlap.
private func nodeBox(_ node: CGPoint) -> CGRect {
    CGRect(x: node.x - 11, y: node.y - 11, width: 22, height: 22)
}

@Test func theBubbleSitsRightOfItsNodeCentredOnIt() throws {
    let node = CGPoint(x: 160, y: 300)
    let placement = try #require(BranchMapBubbleLayout.placement(node: node, size: bubble, visible: visible))
    #expect(placement.side == .trailing)
    #expect(placement.origin == CGPoint(x: 176, y: 260))
    #expect(!CGRect(origin: placement.origin, size: bubble).intersects(nodeBox(node)))
}

@Test func nearTheRightEdgeTheBubbleFlipsLeft() throws {
    // 600 + 100 - 8 = 692 is the last x the bubble may reach; 500 + 16 + 260 passes it.
    let node = CGPoint(x: 500, y: 300)
    let placement = try #require(BranchMapBubbleLayout.placement(node: node, size: bubble, visible: visible))
    #expect(placement.side == .leading)
    #expect(placement.origin.x == CGFloat(500 - 16 - 260))
    #expect(!CGRect(origin: placement.origin, size: bubble).intersects(nodeBox(node)))
}

// MARK: - #0648: the bubble stays inside the map pane

/// Measured in the VM (`0607-scrolled-dark`, run 20261201-113638-98595):
/// the map pane is ~371 pt wide, and after 26 × → the map is scrolled
/// right with "mid commit 3" centred, ~185 pt from either edge. Neither
/// side holds `gap + width` = 276 pt, and the old fallback put the bubble
/// right of the node, past the pane into the Detail pane.
private let scrolledPane = CGRect(x: 700, y: 0, width: 371, height: 500)

@Test func withNoRoomEitherSideTheBubbleGoesUnderTheNodeInsideThePane() throws {
    let node = CGPoint(x: 885, y: 132)
    let placement = try #require(BranchMapBubbleLayout.placement(node: node, size: bubble, visible: scrolledPane))
    #expect(placement.side == .below)
    // Centred on the node: 885 - 130 = 755, inside [708, 1063 - 260 = 803].
    #expect(placement.origin == CGPoint(x: 755, y: 148))
    let frame = CGRect(origin: placement.origin, size: bubble)
    #expect(scrolledPane.insetBy(dx: BranchMapBubbleLayout.margin, dy: 0).contains(frame))
    #expect(!frame.intersects(nodeBox(node)))
}

@Test func inANarrowPaneEveryLaneKeepsTheBubbleInsideThePaneAndOffTheNode() throws {
    let inner = scrolledPane.insetBy(dx: BranchMapBubbleLayout.margin, dy: 0)
    for x in stride(from: scrolledPane.minX + 1, to: scrolledPane.maxX, by: 12) {
        let node = CGPoint(x: x, y: 132)
        let placement = try #require(BranchMapBubbleLayout.placement(node: node, size: bubble, visible: scrolledPane))
        let frame = CGRect(origin: placement.origin, size: bubble)
        #expect(frame.minX >= inner.minX && frame.maxX <= inner.maxX, "node at x \(x): \(frame)")
        #expect(!frame.intersects(nodeBox(node)), "node at x \(x) is covered")
    }
}

@Test func withNoRoomBelowTheNodeTheBubbleGoesOverIt() throws {
    // Rows end at 500 - 8 = 492; 440 + 16 + 80 = 536 passes it.
    let node = CGPoint(x: 885, y: 440)
    let placement = try #require(BranchMapBubbleLayout.placement(node: node, size: bubble, visible: scrolledPane))
    #expect(placement.side == .above)
    #expect(placement.origin == CGPoint(x: 755, y: 440 - 16 - 80))
    #expect(!CGRect(origin: placement.origin, size: bubble).intersects(nodeBox(node)))
}

@Test func aPaneNarrowerThanTheBubbleKeepsItsLeadingEdgeInView() throws {
    let tiny = CGRect(x: 50, y: 0, width: 200, height: 500)
    let placement = try #require(BranchMapBubbleLayout.placement(
        node: CGPoint(x: 220, y: 200), size: bubble, visible: tiny))
    #expect(placement.origin.x == CGFloat(50 + 8))
}

@Test func theBubbleIsClampedIntoTheVisibleRowsBelowThePinnedHeader() throws {
    let top = try #require(BranchMapBubbleLayout.placement(
        node: CGPoint(x: 160, y: 180), size: bubble, visible: visible))
    #expect(top.origin.y == CGFloat(170 + 8))
    let bottom = try #require(BranchMapBubbleLayout.placement(
        node: CGPoint(x: 160, y: 440), size: bubble, visible: visible))
    #expect(bottom.origin.y == CGFloat(450 - 8 - 80))
}

@Test func aNodeOutOfViewOrUnderThePinnedHeaderHasNoBubble() {
    for node in [CGPoint(x: 160, y: 120), CGPoint(x: 160, y: 500), CGPoint(x: 40, y: 300)] {
        #expect(BranchMapBubbleLayout.placement(node: node, size: bubble, visible: visible) == nil)
    }
}

// MARK: - #0610 round 2: the visible rect

/// Measured in the VM on `main` at 7c8839ef: after the status line moved
/// under the map, the scroll geometry's last report was a zero-height rect,
/// `(0, 0, 360, 0)`, while the map was ~540 pt tall -- so the tip at
/// (24, 132) was "not in the visible rows" and its bubble never showed.
@Test func aZeroHeightScrollRectDoesNotHideTheBubbleOnceTheFrameHasASize() throws {
    let scrolled = CGRect(x: 0, y: 0, width: 360, height: 0)
    let tip = CGPoint(x: 24, y: 132)
    let rect = BranchMapBubbleLayout.visibleRect(scrolled: scrolled, viewport: CGSize(width: 360, height: 540))
    #expect(rect == CGRect(x: 0, y: 0, width: 360, height: 540))
    #expect(BranchMapBubbleLayout.placement(node: tip, size: bubble, visible: rect) != nil)
    // The bug's input, unrepaired, hides it.
    #expect(BranchMapBubbleLayout.placement(node: tip, size: bubble, visible: scrolled) == nil)
}

@Test func theVisibleRectKeepsTheScrollPosition() {
    let rect = BranchMapBubbleLayout.visibleRect(
        scrolled: CGRect(x: 100, y: 50, width: 600, height: 0), viewport: CGSize(width: 600, height: 400))
    #expect(rect == visible)
}
