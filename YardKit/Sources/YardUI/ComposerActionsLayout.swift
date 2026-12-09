// ComposerActionsLayout.swift
//
// #0699: the composer's top row — Recent Messages, Co-Author, Fix Up into
// Earlier Commits… and Stash Changes… — in the map's Detail pane, which is
// 264 pt wide inside its padding at the default 1024-pt window. An `HStack`
// proposed that width gave the two buttons what the fixed-size menus left
// (about 60 pt between them) and their labels wrapped one or two letters per
// line. `ComposerActionsFlow` places each item whole, at its ideal size, and
// starts a new line when the next one does not fit, so a button is never
// narrower than its title.

import SwiftUI

/// Where the composer's actions break into lines. Pure, so a test can
/// check the arithmetic without a window.
public nonisolated enum ComposerActionsLayout {
    /// The gap between two items on a line.
    public static let spacing: CGFloat = 8
    /// The gap between two lines.
    public static let lineSpacing: CGFloat = 4

    /// The items on each line, in order, for items `widths` wide placed in
    /// `maxWidth`. An item wider than `maxWidth` gets a line to itself; it
    /// is never split.
    public static func lines(widths: [CGFloat], maxWidth: CGFloat, spacing: CGFloat = spacing) -> [Range<Int>] {
        var lines: [Range<Int>] = []
        var start = 0
        var used: CGFloat = 0
        for (index, width) in widths.enumerated() {
            if index > start, used + spacing + width > maxWidth {
                lines.append(start..<index)
                start = index
                used = width
            } else {
                used += (index > start ? spacing : 0) + width
            }
        }
        if start < widths.count { lines.append(start..<widths.count) }
        return lines
    }
}

/// Lays its subviews out left to right at their ideal sizes, wrapping whole
/// subviews onto the next line (#0699).
struct ComposerActionsFlow: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let maxWidth = proposal.width ?? .infinity
        let lines = ComposerActionsLayout.lines(widths: sizes.map(\.width), maxWidth: maxWidth)
        var width: CGFloat = 0
        var height: CGFloat = 0
        for (number, line) in lines.enumerated() {
            let lineWidth = sizes[line].map(\.width).reduce(0, +)
                + ComposerActionsLayout.spacing * CGFloat(line.count - 1)
            width = max(width, lineWidth)
            height += sizes[line].map(\.height).max() ?? 0
            if number > 0 { height += ComposerActionsLayout.lineSpacing }
        }
        return CGSize(width: proposal.width.map { min($0, width) } ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let lines = ComposerActionsLayout.lines(widths: sizes.map(\.width), maxWidth: bounds.width)
        var y = bounds.minY
        for line in lines {
            let lineHeight = sizes[line].map(\.height).max() ?? 0
            var x = bounds.minX
            for index in line {
                subviews[index].place(
                    at: CGPoint(x: x, y: y + (lineHeight - sizes[index].height) / 2),
                    proposal: ProposedViewSize(sizes[index]))
                x += sizes[index].width + ComposerActionsLayout.spacing
            }
            y += lineHeight + ComposerActionsLayout.lineSpacing
        }
    }
}

/// The composer's top row: the menus, then Fix Up into Earlier Commits…
/// and Stash Changes…, reflowing as whole items (#0699).
struct ComposerActionsRow<Menus: View>: View {
    /// Why Fix Up into Earlier Commits… is disabled, or `nil`.
    let absorbBlockedReason: String?
    /// Why Stash Changes… is disabled, or `nil`.
    let stashBlockedReason: String?
    let isBusy: Bool
    let fixUp: () -> Void
    let stash: () -> Void
    @ViewBuilder let menus: Menus

    var body: some View {
        ComposerActionsFlow {
            menus
            // #0628: part of the composer, so the Commit view (#0619) has it.
            Button("Fix Up into Earlier Commits…", action: fixUp)
                .buttonStyle(.borderless)
                .controlSize(.small)
                .disabled(absorbBlockedReason != nil || isBusy)
                .help(absorbBlockedReason ?? "Fold each staged hunk into the commit that last touched its lines")
                .accessibilityIdentifier("absorb-staged")
            // #0494: Stash Changes… (guide §11 decision 36).
            Button("Stash Changes…", action: stash)
                .buttonStyle(.borderless)
                .controlSize(.small)
                .disabled(stashBlockedReason != nil || isBusy)
                .help(stashBlockedReason ?? "Save the changes as a stash and clean the working tree")
                .accessibilityIdentifier("stash-changes")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
