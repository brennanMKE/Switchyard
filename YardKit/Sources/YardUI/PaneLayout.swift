// PaneLayout.swift
//
// Minimum pane widths for the three-pane Git View shell (#0080). Split-position
// persistence and pane collapse are explicitly out of scope here -- see
// #0080's "Re-scoped 2026-08-18" section: persistence moves to #0083, and a
// draggable divider that can reach zero is treated as MVP-sufficient collapse,
// so there is no fraction or collapsed-state model to carry. This file is
// geometry constants only (criterion 6: no engine logic, view layer only).
//
// `nonisolated`: like `RepositorySummary` in RepositoryLoader.swift, these are
// plain immutable values with no reason to inherit YardUI's
// `.defaultIsolation(MainActor.self)`. Marking the type lets callers off the
// main actor -- including this target's tests -- read it without an `await`.

import SwiftUI

/// Minimum widths for the three fixed panes in `ContentView`'s loaded state,
/// and the window minimum they together require. A caseless enum used purely
/// as a namespace -- there is nothing here to instantiate.
public nonisolated enum PaneLayout {
    /// Sidebar pane minimum width, in points.
    public static let sidebarMinWidth: CGFloat = 260

    /// History pane minimum width, in points.
    public static let historyMinWidth: CGFloat = 360

    /// Detail pane minimum width, in points.
    public static let detailMinWidth: CGFloat = 280

    /// #0792: the sidebar's maximum width. The side columns are secondary,
    /// as in GitUp: any width beyond the two caps goes to the map.
    public static let sidebarMaxWidth: CGFloat = 360

    /// #0792: the detail pane's maximum width.
    public static let detailMaxWidth: CGFloat = 520

    /// The narrowest a window can be while giving every pane its minimum
    /// width. `ContentView`'s `minWidth` must be at least this -- #0409
    /// raised the pane minimums so a typical branch name and a commit's
    /// chips are readable, which raised this sum to 840.
    public static let windowMinWidth: CGFloat = sidebarMinWidth + historyMinWidth + detailMinWidth

    /// #0619: the Commit view's file-list column -- its minimum, the width
    /// it opens at, and its maximum, so a wide window goes to the diff.
    public static let commitFileListMinWidth: CGFloat = 240
    public static let commitFileListIdealWidth: CGFloat = 300
    public static let commitFileListMaxWidth: CGFloat = 420

    /// #0619: the Commit view's diff minimum. With the file list's minimum
    /// it must fit the content area's minimum (`historyMinWidth +
    /// detailMinWidth`), which the Commit view replaces.
    public static let commitDiffMinWidth: CGFloat = 360
}

extension View {
    /// #0792: a secondary column (the sidebar, the detail pane). It opens at
    /// `minWidth`, because the main pane has layout priority, and a divider
    /// can widen it up to `maxWidth`.
    public func sidePane(minWidth: CGFloat, maxWidth: CGFloat) -> some View {
        frame(minWidth: minWidth, maxWidth: maxWidth, maxHeight: .infinity)
    }

    /// #0792: the column that takes every point the side columns don't need.
    /// Without the priority `HSplitView` grows the side columns to their max first.
    public func mainPane(minWidth: CGFloat) -> some View {
        frame(minWidth: minWidth, maxWidth: .infinity, maxHeight: .infinity)
            .layoutPriority(1)
    }
}
