// BranchMapBubble.swift
//
// #0606 (umbrella #0605, guide §11 decision 50): the selected commit's
// bubble on the branch map -- its subject, short id, author, relative
// date (#0641) and refs,
// beside its node, as GitUp shows. `BranchMapBubbleContent` says what the
// bubble prints and `BranchMapBubbleLayout` where it sits; both are pure,
// so `swift test` pins them. `BranchMapCommitBubble` draws it.
//
// #0615 (umbrella #0612): Fixup / Squash / Edit Message / Quick View
// buttons in the `actions` slot, enabled by the same `CommitActionRules` as
// the Commit menu. `BranchMapBubbleActions` says what each button reads and
// whether it is enabled; the overlay takes clicks only while it is shown.

import SwiftUI
import YardGit

/// What the bubble prints for one commit.
public nonisolated struct BranchMapBubbleContent: Equatable, Sendable {
    public let subject: String
    /// `CommitLogEntry.shortOid`: the id the row's accessibility label says.
    public let shortOid: String
    public let author: String
    /// #0641: the author date relative to `now`, abbreviated as File
    /// History's caption has it ("3 days ago"); `nil` when the entry carries
    /// no author time.
    public let date: String?
    /// Local branches (`HEAD`'s first) and a detached `HEAD`.
    public let localRefs: [String]
    /// Remote-tracking branches.
    public let remoteRefs: [String]
    public let tags: [String]

    public init(entry: CommitLogEntry, chips: [RefChip], now: Date = Date()) {
        subject = entry.subject
        shortOid = entry.shortOid
        author = entry.author
        date = entry.authorTime.map { time in
            let formatter = RelativeDateTimeFormatter()
            formatter.unitsStyle = .abbreviated
            return formatter.localizedString(
                for: Date(timeIntervalSince1970: TimeInterval(time)), relativeTo: now)
        }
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
        /// #0648: under the node, when neither side has the bubble's width
        /// -- a map pane narrower than `2 × (gap + width)` around the node.
        case below
        /// #0648: over the node, when `.below` would leave the visible rows.
        case above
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

    /// #0610 round 2: the visible rect in content coordinates -- the scroll
    /// position from the scroll geometry, the size from the scroll view's
    /// frame. A zero-height scroll-geometry rect left over from a first
    /// layout must not hide the bubble once the frame has a real size.
    public static func visibleRect(scrolled: CGRect, viewport: CGSize) -> CGRect {
        CGRect(origin: scrolled.origin, size: viewport)
    }

    /// The bubble's placement beside `node`, or `nil` when the node is not
    /// in the visible rows -- scrolled away, or under the pinned header.
    ///
    /// Right of the node when it fits; otherwise left when that fits; both
    /// vertically centred on the node, clamped into the visible rows.
    /// #0648: when neither side fits inside the visible width (the map pane,
    /// not the content), under the node -- or over it when the rows below
    /// are too short -- horizontally centred on it and clamped into the
    /// pane, so the bubble never runs past the pane into the Detail pane.
    /// It never covers the node: its near edge is always `gap` from the
    /// node's centre, unless the pane is too small for the bubble anywhere.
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
        let highest = rows.minY + margin
        let lowest = max(rows.maxY - margin - size.height, highest)
        if trailingX + size.width <= rows.maxX - margin || leadingX >= rows.minX + margin {
            let side: Side = trailingX + size.width <= rows.maxX - margin ? .trailing : .leading
            let y = min(max(node.y - size.height / 2, highest), lowest)
            return Placement(origin: CGPoint(x: side == .trailing ? trailingX : leadingX, y: y), side: side)
        }
        // #0648: no room beside the node inside the pane. Centre it on the
        // node and keep it in the pane; a pane narrower than the bubble
        // keeps its leading edge (the subject's start) in view.
        let rightmost = max(rows.maxX - margin - size.width, rows.minX + margin)
        let x = min(max(node.x - size.width / 2, rows.minX + margin), rightmost)
        let belowY = node.y + gap
        let aboveY = node.y - gap - size.height
        let side: Side
        if belowY + size.height <= rows.maxY - margin {
            side = .below
        } else if aboveY >= highest {
            side = .above
        } else {
            side = rows.maxY - node.y >= node.y - rows.minY ? .below : .above
        }
        let y = min(max(side == .below ? belowY : aboveY, highest), lowest)
        return Placement(origin: CGPoint(x: x, y: y), side: side)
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
                if let date = content.date {
                    Text(date)
                        .font(.caption)
                        .lineLimit(1)
                        .fixedSize()
                        .accessibilityIdentifier("map-bubble-date")
                }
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
        .shadow(color: Color(nsColor: .shadowColor).opacity(0.18), radius: 6, y: 2)
        // #0648: one element with the bubble's frame, so the VM spike can
        // check the whole bubble lies inside the map pane; its texts and
        // buttons stay separate children.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("map-bubble")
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
///
/// #0610 round 2: two sources, because neither alone is right. The scroll
/// geometry's `visibleRect` gives the scroll position, but its size can be
/// recorded during a first layout at zero height and never re-reported once
/// the scroll view grows (measured in the VM: `(0, 0, 360, 0)` with the map
/// ~540 pt tall), which hid the bubble for good. The scroll view's own frame
/// size, from ordinary layout, is always current.
@Observable
final class BranchMapScrollTracker {
    /// The scroll geometry's last visible rect; its origin is the scroll position.
    var scrolledRect: CGRect = .zero
    /// The scroll view's frame size, from layout.
    var viewportSize: CGSize = .zero

    var visibleRect: CGRect {
        BranchMapBubbleLayout.visibleRect(scrolled: scrolledRect, viewport: viewportSize)
    }
}

/// #0615: the bubble's buttons -- what each reads, whether it is enabled,
/// and its tooltip. Pure, so `swift test` pins it; the rules are
/// `CommitActionRules`, the same ones the Commit menu renders.
public nonisolated enum BranchMapBubbleActions {
    public enum Kind: Equatable, Sendable {
        /// A history action, run through the same `perform` as the menus.
        case commit(CommitAction)
        /// #0608: shows the commit's Quick View in the main window, as
        /// Space does.
        case quickView
    }

    public struct Item: Equatable, Sendable {
        public let kind: Kind
        public let title: String
        public let isEnabled: Bool
        /// The tooltip: the menu title and its shortcut, or why it is
        /// disabled.
        public let help: String
        /// The button's accessibility identifier.
        public let identifier: String
    }

    /// The history actions on the bubble, left to right.
    public static let commitActions: [CommitAction] = [.fixupIntoParent, .squashIntoParent, .editMessage]

    /// The bubble's buttons for one commit's `states` (from
    /// `CommitActionRules.states`). Quick View is included only when the
    /// map can open a commit's changes.
    public static func items(_ states: [CommitActionState], quickView: Bool) -> [Item] {
        let byAction = Dictionary(states.map { ($0.action, $0) }, uniquingKeysWith: { first, _ in first })
        var items = commitActions.map { action in
            // A state the rules did not return is treated as disabled.
            let reason: String? = if let state = byAction[action] { state.disabledReason } else { "Select a commit first" }
            return Item(
                kind: .commit(action), title: shortTitle(action), isEnabled: reason == nil,
                help: help(action, disabledReason: reason), identifier: "map-bubble-\(action.rawValue)")
        }
        if quickView {
            items.append(Item(
                kind: .quickView, title: "Quick View", isEnabled: true,
                help: "Show this commit’s changes here (Space)",
                identifier: "map-bubble-quickView"))
        }
        return items
    }

    /// The button's title: the menu title without "with Parent" or the
    /// ellipsis, so four fit the bubble's width on one line.
    public static func shortTitle(_ action: CommitAction) -> String {
        switch action {
        case .fixupIntoParent: "Fixup"
        case .squashIntoParent: "Squash"
        case .editMessage: "Edit Message"
        default: action.title
        }
    }

    /// "Fixup with Parent (F or ⌥⌘F)" when enabled; "Fixup with Parent —
    /// <reason>" when not.
    public static func help(_ action: CommitAction, disabledReason: String?) -> String {
        let title = action.title
        if let disabledReason { return "\(title) — \(disabledReason)" }
        var keys = action.shortcut.map(shortcutText) ?? ""
        if action == .fixupIntoParent { keys = "F or " + keys }
        return keys.isEmpty ? title : "\(title) (\(keys))"
    }

    /// A shortcut as the menu bar prints it: ⌃⌥⇧⌘ then the key, uppercased.
    public static func shortcutText(_ shortcut: KeyboardShortcut) -> String {
        var text = ""
        if shortcut.modifiers.contains(.control) { text += "⌃" }
        if shortcut.modifiers.contains(.option) { text += "⌥" }
        if shortcut.modifiers.contains(.shift) { text += "⇧" }
        if shortcut.modifiers.contains(.command) { text += "⌘" }
        return text + String(shortcut.key.character).uppercased()
    }
}

/// #0615: the bubble's row of buttons. Borderless, caption-sized, so the
/// four fit the bubble's 240-pt inner width. Enabled ones are drawn in the
/// accent colour and disabled ones in `.tertiary`: a borderless button is
/// otherwise plain grey text either way (measured in the VM), so neither
/// would read as clickable. Both styles are semantic, Light and Dark.
struct BranchMapBubbleButtons: View {
    let items: [BranchMapBubbleActions.Item]
    let onAction: (BranchMapBubbleActions.Kind) -> Void
    /// #0626: the pointer entered (`true`) or left (`false`) a button.
    var onHover: (BranchMapBubbleActions.Kind, Bool) -> Void = { _, _ in }

    var body: some View {
        Divider()
        HStack(spacing: 10) {
            ForEach(items, id: \.identifier) { item in
                Button(item.title) { onAction(item.kind) }
                    .foregroundStyle(item.isEnabled ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    .disabled(!item.isEnabled)
                    .help(item.help)
                    .onHover { onHover(item.kind, $0) }
                    .accessibilityIdentifier(item.identifier)
                    .fixedSize()
            }
        }
        .buttonStyle(.borderless)
        .font(.caption)
        .controlSize(.small)
    }
}

/// The bubble placed beside its node. Reads the tracker, so it alone
/// follows the scroll; hidden (and silent to VoiceOver) while its node is
/// out of view. #0615: it takes clicks only while shown, so its buttons
/// work and a hidden bubble never swallows a click meant for a node.
struct BranchMapBubbleOverlay: View {
    let content: BranchMapBubbleContent
    /// The node's centre in content coordinates.
    let node: CGPoint
    let tracker: BranchMapScrollTracker
    /// #0615: the buttons; empty draws none.
    var items: [BranchMapBubbleActions.Item] = []
    var onAction: (BranchMapBubbleActions.Kind) -> Void = { _ in }
    /// #0626: the pointer entered or left one of the buttons.
    var onHover: (BranchMapBubbleActions.Kind, Bool) -> Void = { _, _ in }

    @State private var size: CGSize = .zero

    var body: some View {
        let placement = BranchMapBubbleLayout.placement(
            node: node, size: size, visible: tracker.visibleRect)
        BranchMapCommitBubble(content: content) {
            if !items.isEmpty {
                BranchMapBubbleButtons(items: items, onAction: onAction, onHover: onHover)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGSize.self, of: { $0.size }) { size = $0 }
        .offset(x: placement?.origin.x ?? 0, y: placement?.origin.y ?? 0)
        .opacity(placement == nil ? 0 : 1)
        .allowsHitTesting(placement != nil)
        .accessibilityHidden(placement == nil)
    }
}
