// ToolbarLayout.swift
//
// The toolbar's items, groups, label choices and width budget, as a model
// `ToolbarLayoutTests` reach without a window.
//
// #0794: the toolbar reads left to right as where you are, how that stands
// against the remote, what you can do about it, and how to take it back:
//
//   ( ⑂ main ⌄ )  in sync   ( Fetch  Pull  Push )   ( ↶  ↷  🕘⌄ )
//
// #0653 made the toolbar fit the window; #0740 separated its glass groups.
// Widths marked "measured" are from the VM's UI hierarchy dumps
// (build/ui-tests/20261201-195731-96527 spike-0633-light, spike-0606-dark,
// and build/ui-tests/0740-run1) and text widths from
// `NSString.size(withAttributes:)` with the same fonts. Widths marked
// "derived" are #0794's, not yet measured.

import AppKit
import SwiftUI
import YardGit

/// The toolbar's items, groups, label choices and the widths they add up to.
public nonisolated enum ToolbarLayout {

    /// How a toolbar button shows its `Label`.
    public enum LabelMode: Sendable {
        case titleAndIcon, iconOnly
    }

    /// #0794: one toolbar item, left to right.
    public enum Item: String, CaseIterable, Sendable {
        case branch, status, fetch, pull, push, undo, redo, recentOperations
    }

    /// #0794: the toolbar's groups, left to right. macOS 26's toolbar
    /// merges adjacent button items into one capsule whatever
    /// `ToolbarItemGroup` they were declared in (#0740), so ContentView
    /// puts a `ToolbarSpacer(.fixed)` between every two glass groups, and
    /// the journal's three controls share one `ToolbarItem`.
    public static let groups: [[Item]] = [
        [.branch],
        [.status],
        [.fetch, .pull, .push],
        [.undo, .redo, .recentOperations],
    ]

    /// #0794: the items drawn as plain text with no glass behind them. A
    /// status is not a control, so it must not look like one.
    public static let plainItems: Set<Item> = [.status]

    /// The group an item belongs to, as an index into `groups`.
    public static func group(of item: Item) -> Int {
        groups.firstIndex { $0.contains(item) } ?? -1
    }

    /// #0794 round 2: Undo and Redo keep the step's name ("Undo Fixup") as
    /// a visible title (guide §11 decision 50): an icon-only toolbar item's
    /// accessibility label is unreliable on macOS 26.
    public static let journalLabel: LabelMode = .titleAndIcon

    /// #0794: Fetch, Pull and Push show their titles when the toolbar
    /// still fits the window with them, and their icons alone when not.
    public static func remoteLabel(
        windowWidth: CGFloat, state: WhereAmI?, remotes: [String],
        undoTitle: String = "Undo", redoTitle: String = "Redo"
    ) -> LabelMode {
        requiredWidth(state: state, remotes: remotes, remoteLabel: .titleAndIcon,
                      undoTitle: undoTitle, redoTitle: redoTitle)
            <= availableWidth(windowWidth: windowWidth) ? .titleAndIcon : .iconOnly
    }

    /// The branch status shows its compact form ("↑1 ↓1"); the sentence
    /// ("↑1 ↓1 diverged from origin") is its help and accessibility label.
    public static let compactStatus = true

    // MARK: Widths, in points

    /// Traffic lights: the title block starts at x = 92. Measured.
    static let leadingInset: CGFloat = 92
    /// The window title block ("toolbar-repo" over "remote-main"): 160 pt,
    /// x = 92…252, when the toolbar was full. Measured.
    static let titleReserve: CGFloat = 160
    /// What a `ToolbarSpacer(.fixed)` between two glass groups adds.
    /// Measured (#0740). Counted between every two `groups`, the plain
    /// status included, which over-counts.
    static let groupSpacing: CGFloat = 16
    /// The last item ends 4 pt from the window's edge. Measured.
    static let trailingInset: CGFloat = 4
    /// A titled button is its title plus 54: Fetch 85 (34.0). Measured.
    static let titledPadding: CGFloat = 54
    /// An icon-only button: Fetch 38, Pull 37, Push 41 — the widest. Measured.
    static let iconOnlyWidth: CGFloat = 41
    /// The branch menu is its title plus 52: 130 for "remote-main" (77.8).
    /// Measured.
    static let branchMenuPadding: CGFloat = 52
    /// The branch item around its menu: 3 + menu + 4. Measured.
    static let branchItemPadding: CGFloat = 7
    /// #0794: the plain status item is its text plus `statusHorizontalPadding`
    /// on both sides. Derived.
    public static let statusHorizontalPadding: CGFloat = 6
    /// A titled Undo or Redo is its title plus 36. Measured (#0740).
    static let journalTitledPadding: CGFloat = 36
    /// The Recent Operations menu inside the journal's item: 50. Measured.
    static let journalMenuWidth: CGFloat = 50

    /// Toolbar buttons' titles: the system font at the regular size.
    static var buttonFont: NSFont { NSFont.systemFont(ofSize: NSFont.systemFontSize) }
    /// The branch status: `.callout` (12 pt).
    static var statusFont: NSFont { NSFont.systemFont(ofSize: 12) }

    // MARK: Text

    /// The branch status the toolbar shows: compact when `compactStatus`,
    /// else the sentence. `nil` when HEAD is not on a branch.
    public static func statusText(for state: WhereAmI, remotes: [String]) -> String? {
        compactStatus
            ? ToolbarBranchStatus.compactSyncText(for: state)
            : ToolbarBranchStatus.syncText(for: state, remotes: remotes)
    }

    // MARK: Budget

    /// The width the toolbar's items may use in a window `windowWidth` wide.
    public static func availableWidth(windowWidth: CGFloat) -> CGFloat {
        windowWidth - leadingInset - titleReserve - trailingInset
    }

    /// The width the toolbar takes with Fetch, Pull and Push shown as
    /// `remoteLabel`: its items plus a `groupSpacing` between every two
    /// `groups`.
    public static func requiredWidth(
        state: WhereAmI?, remotes: [String], remoteLabel: LabelMode,
        undoTitle: String = "Undo", redoTitle: String = "Redo"
    ) -> CGFloat {
        itemsWidth(state: state, remotes: remotes, remoteLabel: remoteLabel,
                   undoTitle: undoTitle, redoTitle: redoTitle)
            + CGFloat(groups.count - 1) * groupSpacing
    }

    /// The width the toolbar's items take, left to right: branch, status,
    /// Fetch, Pull, Push, Undo, Redo, Recent Operations.
    public static func itemsWidth(
        state: WhereAmI?, remotes: [String], remoteLabel: LabelMode,
        undoTitle: String = "Undo", redoTitle: String = "Redo"
    ) -> CGFloat {
        let branchTitle = state.map(ToolbarBranchStatus.title(for:)) ?? "No repository"
        let branch = textWidth(branchTitle, buttonFont) + branchMenuPadding + branchItemPadding
        let status: CGFloat = if let state, let text = statusText(for: state, remotes: remotes) {
            textWidth(text, statusFont) + 2 * statusHorizontalPadding
        } else {
            0
        }
        let remote = RemoteOperation.allCases.reduce(CGFloat(0)) { sum, operation in
            switch remoteLabel {
            case .titleAndIcon:
                sum + textWidth(ToolbarBranchStatus.buttonTitle(operation, for: state), buttonFont) + titledPadding
            case .iconOnly: sum + iconOnlyWidth
            }
        }
        let journal = textWidth(undoTitle, buttonFont) + textWidth(redoTitle, buttonFont)
            + 2 * journalTitledPadding + journalMenuWidth
        return branch + status + remote + journal
    }

    /// Whether every item fits beside the title, with no overflow menu,
    /// with Fetch, Pull and Push as `remoteLabel(windowWidth:state:remotes:)`
    /// shows them.
    public static func fits(
        windowWidth: CGFloat, state: WhereAmI?, remotes: [String],
        undoTitle: String = "Undo", redoTitle: String = "Redo"
    ) -> Bool {
        let label = remoteLabel(windowWidth: windowWidth, state: state, remotes: remotes,
                                undoTitle: undoTitle, redoTitle: redoTitle)
        return requiredWidth(state: state, remotes: remotes, remoteLabel: label,
                             undoTitle: undoTitle, redoTitle: redoTitle)
            <= availableWidth(windowWidth: windowWidth)
    }

    private static func textWidth(_ text: String, _ font: NSFont) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: font]).width
    }
}

extension View {
    /// Applies `ToolbarLayout`'s label choice with the system label styles,
    /// so an icon-only button keeps its title as the accessibility label.
    @ViewBuilder
    func toolbarLabelMode(_ mode: ToolbarLayout.LabelMode) -> some View {
        switch mode {
        case .titleAndIcon: labelStyle(.titleAndIcon)
        case .iconOnly: labelStyle(.iconOnly)
        }
    }
}
