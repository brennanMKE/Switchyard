// ContentModeTests.swift
//
// #0618 pins the content area's two modes (guide §11 decision 50): the
// sidebar's Map and Commit rows in that order, their ⌘1/⌘2 keys, the rows'
// identifiers the VM spike finds them by, and the Commit row's changed-file
// badge rule.
//
// Imports YardUI WITHOUT `@testable`, matching this target's idiom: the
// pinned members are `public`.

import Testing
import YardUI

@Test("Map is first, then Commit")
func contentModesInSidebarOrder() {
    #expect(ContentMode.allCases == [.map, .commit])
    #expect(ContentMode.allCases.map(\.title) == ["Map", "Commit"])
}

@Test("Map is ⌘1 and Commit is ⌘2")
func contentModeShortcuts() {
    #expect(ContentMode.map.shortcutKey == "1")
    #expect(ContentMode.commit.shortcutKey == "2")
}

@Test("the rows carry the identifiers the spike uses")
func contentModeIdentifiers() {
    #expect(ContentMode.map.accessibilityIdentifier == "sidebar-map")
    #expect(ContentMode.commit.accessibilityIdentifier == "sidebar-commit")
}

@Test("a clean working tree shows no badge")
func cleanTreeHasNoBadge() {
    #expect(ContentMode.badgeText(changedFiles: 0) == nil)
}

@Test("the badge is the changed-file count")
func badgeIsTheCount() {
    #expect(ContentMode.badgeText(changedFiles: 1) == "1")
    #expect(ContentMode.badgeText(changedFiles: 12) == "12")
}

@Test("#0619: the Changes view stacks beside the map and sits side by side in the Commit view")
func changesLayoutPerMode() {
    #expect(ContentMode.map.changesLayout == .stacked)
    #expect(ContentMode.commit.changesLayout == .sideBySide)
}
