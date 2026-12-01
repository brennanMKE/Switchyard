// ContentMode.swift
//
// #0618 (guide §11 decision 50): the window is the sidebar plus one content
// area, and the sidebar's Map (⌘1) and Commit (⌘2) rows choose what that
// area shows. Quick View, Blame and File History are not modes here: they
// are states of the map that Esc returns from.
//
// The View menu carries the same two items, so ⌘1 and ⌘2 are real menu key
// equivalents -- the focused-scene pattern `FileInspectorCommands` uses.

import SwiftUI

/// What the content area right of the sidebar shows. `nonisolated`: plain
/// values, read by this target's tests off the main actor.
public nonisolated enum ContentMode: String, CaseIterable, Sendable {
    /// The branch map, with the Detail pane beside it.
    case map
    /// Staging and the composer, full width.
    case commit

    /// The sidebar row's and the View menu item's title.
    public var title: String {
        switch self {
        case .map: "Map"
        case .commit: "Commit"
        }
    }

    /// The sidebar row's SF Symbol.
    public var systemImage: String {
        switch self {
        case .map: "map"
        case .commit: "square.and.pencil"
        }
    }

    /// The key that, with ⌘, selects this mode.
    public var shortcutKey: Character {
        switch self {
        case .map: "1"
        case .commit: "2"
        }
    }

    /// The sidebar row's accessibility identifier.
    public var accessibilityIdentifier: String {
        "sidebar-\(rawValue)"
    }

    /// #0619: how the Changes view lays out in this mode -- stacked in the
    /// map's Detail pane, side by side in the Commit view.
    public var changesLayout: WorkingChangesLayout {
        switch self {
        case .map: .stacked
        case .commit: .sideBySide
        }
    }

    /// The Commit row's badge: the number of changed files, or `nil` -- no
    /// badge -- when the working tree is clean.
    public static func badgeText(changedFiles: Int) -> String? {
        changedFiles > 0 ? "\(changedFiles)" : nil
    }
}

/// What View ▸ Map and View ▸ Commit act on: the focused window's mode and
/// how to change it.
public struct ContentModeMenuTarget {
    public let mode: ContentMode
    public let select: (ContentMode) -> Void

    public init(mode: ContentMode, select: @escaping (ContentMode) -> Void) {
        self.mode = mode
        self.select = select
    }
}

extension FocusedValues {
    @Entry public var contentModeMenuTarget: ContentModeMenuTarget? = nil
}

/// View ▸ Map (⌘1) and View ▸ Commit (⌘2).
public struct ContentModeCommands: Commands {
    @FocusedValue(\.contentModeMenuTarget) private var target

    public init() {}

    public var body: some Commands {
        CommandGroup(before: .toolbar) {
            ForEach(ContentMode.allCases, id: \.self) { mode in
                Button(mode.title) { target?.select(mode) }
                    .keyboardShortcut(KeyEquivalent(mode.shortcutKey), modifiers: .command)
                    .disabled(target == nil)
            }
            Divider()
        }
    }
}
