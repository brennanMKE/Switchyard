// ToolbarLayout.swift
//
// #0653: the toolbar's width budget. #0633 gave every toolbar item a title
// and a sentence of branch status, and at the VM's 1024-pt window that no
// longer fit: Pull, Push and Open… went into the » overflow menu and the
// sidebar's `.searchable` field — which an `HSplitView` puts in the toolbar —
// collapsed to a Search button. The filter now lives in the sidebar itself
// (`SidebarFilterField`), and the toolbar's label choices live here, where
// `requiredWidth` can add them up without a window: ToolbarLayoutTests fail
// when the toolbar grows past `PaneLayout.windowMinWidth` again.
//
// Every width below was measured, not estimated: from the UI hierarchy the
// milestone-end VM run dumped (build/ui-tests/20261201-195731-96527,
// spike-0633-light, and spike-0606-dark from the run before #0633) and text
// widths from `NSString.size(withAttributes:)` with the same fonts.

import AppKit
import SwiftUI
import YardGit

/// The toolbar's label choices and the widths they add up to.
public nonisolated enum ToolbarLayout {

    /// How a toolbar button shows its `Label`.
    public enum LabelMode: Sendable {
        case titleAndIcon, iconOnly
    }

    /// Fetch, Pull and Push show their icon alone. The title with its count
    /// ("Pull ↓3") stays the accessibility label and the help text.
    public static let remoteLabel: LabelMode = .iconOnly

    /// Open… shows its icon alone; File ▸ Open… (⌘O) carries the title.
    public static let openLabel: LabelMode = .iconOnly

    /// #0740: one toolbar item, left to right.
    public enum Item: String, CaseIterable, Sendable {
        case branch, undo, recentOperations, redo, fetch, pull, push, open
    }

    /// #0740: the toolbar's glass groups, left to right. macOS 26's toolbar
    /// merges adjacent button items into one capsule whatever
    /// `ToolbarItemGroup` they were declared in, so ContentView puts a
    /// `ToolbarSpacer(.fixed)` between every two groups here, and the
    /// journal's three controls share one `ToolbarItem` so the menu cannot
    /// split Undo from Redo.
    public static let groups: [[Item]] = [
        [.branch],
        [.undo, .recentOperations, .redo],
        [.fetch, .pull, .push],
        [.open],
    ]

    /// The group an item belongs to, as an index into `groups`.
    public static func group(of item: Item) -> Int {
        groups.firstIndex { $0.contains(item) } ?? -1
    }

    /// The branch status shows its compact form ("↑1 ↓1"); the sentence
    /// ("↑1 ↓1 diverged from origin") is its help and accessibility label.
    public static let compactStatus = true

    // MARK: Measured widths, in points

    /// Traffic lights: the title block starts at x = 92.
    static let leadingInset: CGFloat = 92
    /// The window title block ("toolbar-repo" over "remote-main"): 160 pt,
    /// x = 92…252, when the toolbar was full.
    static let titleReserve: CGFloat = 160
    /// #0740: what a `ToolbarSpacer(.fixed)` between two glass groups adds.
    /// Measured in the VM (build/ui-tests/0740-run1, spike-0740 v1, Dark,
    /// 1024 pt): the grouped toolbar spans 589 pt where its items add up
    /// to 541, so the three spacers take 48.
    static let groupSpacing: CGFloat = 16
    /// #0740: Undo or Redo inside the journal's one `ToolbarItem` is its
    /// title plus 36: Undo 67 (32.5), Redo 67 (31.1).
    static let journalTitledPadding: CGFloat = 36
    /// #0740: the Recent Operations menu between them: 50.
    static let journalMenuWidth: CGFloat = 50
    /// #0740: the branch control's trailing padding, so the capsule's
    /// rounded end does not clip the status ("in sync").
    public static let branchTrailingPadding: CGFloat = 10
    /// The last item ends 4 pt from the window's edge (1020 of 1024).
    static let trailingInset: CGFloat = 4
    /// A titled button is its title plus 54: Undo 86 (title 32.5), Redo 81
    /// (31.1), Fetch 85 (34.0) — the widest padding, 53.5, rounded up.
    static let titledPadding: CGFloat = 54
    /// An icon-only button: Fetch 38, Pull 37, Push 41 (spike-0606) — the widest.
    static let iconOnlyWidth: CGFloat = 41
    /// The icon-only Open… item: 44 (spike-0606).
    static let openIconOnlyWidth: CGFloat = 44
    /// The icon-only Recent Operations menu: 56.
    static let recentOperationsWidth: CGFloat = 56
    /// The branch menu is its title plus 52: 130 for "remote-main" (77.8).
    static let branchMenuPadding: CGFloat = 52
    /// The branch group around menu and status: 293 = 3 + 130 + 5 + 151 + 4.
    static let branchGroupPadding: CGFloat = 12
    /// The branch group with no status line: 3 + menu + 4.
    static let branchGroupPaddingWithoutStatus: CGFloat = 7

    /// Toolbar buttons' titles: the system font at the regular size.
    static var buttonFont: NSFont { NSFont.systemFont(ofSize: NSFont.systemFontSize) }
    /// The branch status: `.callout` (12 pt; "↑1 ↓1 diverged from origin"
    /// measures 150.9 and the dump's frame is 151).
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

    /// The width the toolbar takes: its items plus a `groupSpacing` between
    /// every two `groups`.
    public static func requiredWidth(
        state: WhereAmI?, remotes: [String], undoTitle: String, redoTitle: String
    ) -> CGFloat {
        itemsWidth(state: state, remotes: remotes, undoTitle: undoTitle, redoTitle: redoTitle)
            + CGFloat(groups.count - 1) * groupSpacing
    }

    /// The width the toolbar's items take, left to right: branch group,
    /// Undo, Recent Operations, Redo, Fetch, Pull, Push, Open….
    public static func itemsWidth(
        state: WhereAmI?, remotes: [String], undoTitle: String, redoTitle: String
    ) -> CGFloat {
        let branchTitle = state.map(ToolbarBranchStatus.title(for:)) ?? "No repository"
        let menu = textWidth(branchTitle, buttonFont) + branchMenuPadding
        let branchGroup: CGFloat = if let state, let status = statusText(for: state, remotes: remotes) {
            menu + branchGroupPadding + textWidth(status, statusFont) + branchTrailingPadding
        } else {
            menu + branchGroupPaddingWithoutStatus + branchTrailingPadding
        }
        let journal = textWidth(undoTitle, buttonFont) + textWidth(redoTitle, buttonFont)
            + 2 * journalTitledPadding + journalMenuWidth
        let remote = RemoteOperation.allCases.reduce(CGFloat(0)) { sum, operation in
            sum + button(ToolbarBranchStatus.buttonTitle(operation, for: state), remoteLabel, iconOnly: iconOnlyWidth)
        }
        let open = button("Open…", openLabel, iconOnly: openIconOnlyWidth)
        return branchGroup + journal + remote + open
    }

    /// Whether every item fits beside the title, with no overflow menu.
    public static func fits(
        windowWidth: CGFloat, state: WhereAmI?, remotes: [String],
        undoTitle: String = "Undo", redoTitle: String = "Redo"
    ) -> Bool {
        requiredWidth(state: state, remotes: remotes, undoTitle: undoTitle, redoTitle: redoTitle)
            <= availableWidth(windowWidth: windowWidth)
    }

    private static func button(_ title: String, _ mode: LabelMode, iconOnly: CGFloat) -> CGFloat {
        switch mode {
        case .titleAndIcon: titled(title)
        case .iconOnly: iconOnly
        }
    }

    private static func titled(_ title: String) -> CGFloat {
        textWidth(title, buttonFont) + titledPadding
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
