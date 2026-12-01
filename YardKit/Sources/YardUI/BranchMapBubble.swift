// BranchMapBubble.swift
//
// #0606 (umbrella #0605, guide §11 decision 50): the selected commit's
// bubble on the branch map -- its subject, short id, author and refs,
// beside its node, as GitUp shows. `BranchMapBubbleContent` says what the
// bubble prints and `BranchMapBubbleLayout` where it sits; both are pure,
// so `swift test` pins them. `BranchMapCommitBubble` draws it.
//
// #0615 adds Fixup / Squash / Edit Message / Quick View buttons: they go in
// the `actions` slot, and that issue removes `.allowsHitTesting(false)` from
// the overlay in `BranchMapView` so the buttons take clicks.

import SwiftUI
import YardGit

/// What the bubble prints for one commit.
public nonisolated struct BranchMapBubbleContent: Equatable, Sendable {
    public let subject: String
    /// `CommitLogEntry.shortOid`: the id the row's accessibility label says.
    public let shortOid: String
    public let author: String
    /// Local branches (`HEAD`'s first) and a detached `HEAD`.
    public let localRefs: [String]
    /// Remote-tracking branches.
    public let remoteRefs: [String]
    public let tags: [String]

    public init(entry: CommitLogEntry, chips: [RefChip]) {
        subject = entry.subject
        shortOid = entry.shortOid
        author = entry.author
        localRefs = chips.filter { $0.kind == .localBranch || $0.kind == .detachedHead }.map(\.name)
        remoteRefs = chips.filter { $0.kind == .remoteBranch }.map(\.name)
        tags = chips.filter { $0.kind == .tag }.map(\.name)
    }
}

/// Where the bubble sits, in the map's content coordinates (the pinned
/// header's top-left is the origin, so a node's y is
/// `BranchMapGeometry.headerHeight + BranchMapGeometry.y(row:)`).
public nonisolated enum BranchMapBubbleLayout {
    public enum Side: Equatable, Sendable {
        /// Right of the node.
        case trailing
        /// Left of the node -- the flip near the window's right edge.
        case leading
    }

    public struct Placement: Equatable, Sendable {
        /// The bubble's top-left corner.
        public let origin: CGPoint
        public let side: Side
    }

    /// The bubble's width; its height follows its text.
    public static let width: CGFloat = 260
    /// From the node's centre to the bubble's near edge. Clears the
    /// selection ring (radius `nodeRadius + 5.5`, stroked 2.5 wide) and the
    /// node's 22-pt hit target.
    public static let gap: CGFloat = 16
    /// Kept clear between the bubble and the visible edges.
    public static let margin: CGFloat = 8

    /// The bubble's placement beside `node`, or `nil` when the node is not
    /// in the visible rows -- scrolled away, or under the pinned header.
    ///
    /// Right of the node when it fits; otherwise left when that fits;
    /// otherwise whichever side has more room. Vertically centred on the
    /// node, clamped into the visible rows. It never covers the node: the
    /// bubble's near edge is always `gap` from the node's centre.
    public static func placement(
        node: CGPoint, size: CGSize, visible: CGRect,
        pinnedHeader: CGFloat = BranchMapGeometry.headerHeight
    ) -> Placement? {
        let rows = CGRect(
            x: visible.minX, y: visible.minY + pinnedHeader,
            width: visible.width, height: max(visible.height - pinnedHeader, 0))
        guard rows.contains(node) else { return nil }
        let trailingX = node.x + gap
        let leadingX = node.x - gap - size.width
        let fitsTrailing = trailingX + size.width <= rows.maxX - margin
        let fitsLeading = leadingX >= rows.minX + margin
        let side: Side
        if fitsTrailing {
            side = .trailing
        } else if fitsLeading {
            side = .leading
        } else {
            side = rows.maxX - node.x >= node.x - rows.minX ? .trailing : .leading
        }
        let lowest = rows.maxY - margin - size.height
        let highest = rows.minY + margin
        let y = min(max(node.y - size.height / 2, highest), max(lowest, highest))
        return Placement(origin: CGPoint(x: side == .trailing ? trailingX : leadingX, y: y), side: side)
    }
}

/// The bubble itself. Every colour is semantic, so it reads in Light and
/// Dark (decision 50). `actions` is #0615's slot for buttons, drawn last.
struct BranchMapCommitBubble<Actions: View>: View {
    let content: BranchMapBubbleContent
    let actions: Actions

    init(content: BranchMapBubbleContent, @ViewBuilder actions: () -> Actions) {
        self.content = content
        self.actions = actions()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(content.subject)
                .font(.headline)
                .lineLimit(2)
                .accessibilityIdentifier("map-bubble-subject")
            HStack(spacing: 6) {
                Text(content.shortOid)
                    .font(.caption.monospaced())
                    .accessibilityIdentifier("map-bubble-oid")
                Text(content.author)
                    .font(.caption)
                    .lineLimit(1)
                    .accessibilityIdentifier("map-bubble-author")
            }
            .foregroundStyle(.secondary)
            refLine(content.localRefs, symbol: "arrow.triangle.branch", id: "map-bubble-local")
            refLine(content.remoteRefs, symbol: "cloud", id: "map-bubble-remote")
            refLine(content.tags, symbol: "tag", id: "map-bubble-tags")
            actions
        }
        .padding(10)
        .frame(width: BranchMapBubbleLayout.width, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(nsColor: .separatorColor)))
        .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
    }

    @ViewBuilder
    private func refLine(_ names: [String], symbol: String, id: String) -> some View {
        if !names.isEmpty {
            Label(names.joined(separator: ", "), systemImage: symbol)
                .font(.caption)
                .lineLimit(2)
                .labelStyle(.titleAndIcon)
                .accessibilityIdentifier(id)
        }
    }
}

extension BranchMapCommitBubble where Actions == EmptyView {
    init(content: BranchMapBubbleContent) {
        self.init(content: content) { EmptyView() }
    }
}

/// The scroll view's visible rect, kept out of `BranchMapView`'s own state
/// so a scroll redraws only the bubble, not every strip.
@Observable
final class BranchMapScrollTracker {
    var visibleRect: CGRect = .zero
}

/// The bubble placed beside its node. Reads the tracker, so it alone
/// follows the scroll; hidden (and silent to VoiceOver) while its node is
/// out of view.
struct BranchMapBubbleOverlay: View {
    let content: BranchMapBubbleContent
    /// The node's centre in content coordinates.
    let node: CGPoint
    let tracker: BranchMapScrollTracker

    @State private var size: CGSize = .zero

    var body: some View {
        let placement = BranchMapBubbleLayout.placement(
            node: node, size: size, visible: tracker.visibleRect)
        BranchMapCommitBubble(content: content)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { size = $0 }
            .offset(x: placement?.origin.x ?? 0, y: placement?.origin.y ?? 0)
            .opacity(placement == nil ? 0 : 1)
            .accessibilityHidden(placement == nil)
    }
}
