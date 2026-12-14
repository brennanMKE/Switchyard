// PaneLayoutTests.swift
//
// `PaneLayout` is `public`, so this target imports YardUI WITHOUT `@testable`
// -- matching RepositoryLoaderTests and ContentViewPublicAPITests, so a member
// that silently dropped to internal would fail to compile here (#0116's
// failure class), rather than being masked by `@testable` access.
//
// `import Foundation` is required here even though nothing below names a
// Foundation type directly: `PaneLayout`'s properties are `CGFloat`, and
// without a direct import (SE-0444 member import visibility) `#expect`'s
// diffing macro cannot see `CGFloat`'s `Equatable` conformance and silently
// reports two bit-identical values as unequal. Measured: the same `==`
// expression printed `true` via `String(describing:)` and failed via
// `#expect` in this file until this import was added.

import Testing
import Foundation
import YardUI

@Test("Every pane's minimum width is positive, so no pane can be dragged to unusable")
func paneMinimumWidthsAreAllPositive() {
    let minimums = [
        PaneLayout.sidebarMinWidth,
        PaneLayout.historyMinWidth,
        PaneLayout.detailMinWidth,
    ]
    #expect(minimums.count == 3)
    for minimum in minimums {
        #expect(minimum > 0)
    }
}

@Test("windowMinWidth is exactly the sum of the three pane minimums")
func windowMinWidthIsTheSumOfPaneMinimums() {
    let computedWidth = PaneLayout.windowMinWidth
    let computedSum = PaneLayout.sidebarMinWidth + PaneLayout.historyMinWidth + PaneLayout.detailMinWidth
    #expect(computedWidth == computedSum)
}

@Test("the window minimum is 900 pt, wide enough for a readable sidebar, graph and detail (#0409)")
func windowMinWidthIsReadable() {
    #expect(PaneLayout.windowMinWidth == 900)
    #expect(PaneLayout.sidebarMinWidth >= 260)
}

@Test("#0619: the Commit view's two columns fit the content area's minimum, and the file list's range is ordered")
func commitViewColumnsFitTheContentArea() {
    #expect(PaneLayout.commitFileListMinWidth + PaneLayout.commitDiffMinWidth
        <= PaneLayout.historyMinWidth + PaneLayout.detailMinWidth)
    #expect(PaneLayout.commitFileListMinWidth <= PaneLayout.commitFileListIdealWidth)
    #expect(PaneLayout.commitFileListIdealWidth <= PaneLayout.commitFileListMaxWidth)
}

@Test("#0792: the side columns are capped, and at both caps the map is still the widest column of a 1440 pt window")
func sideColumnsAreCapped() {
    #expect(PaneLayout.sidebarMaxWidth >= PaneLayout.sidebarMinWidth)
    #expect(PaneLayout.detailMaxWidth >= PaneLayout.detailMinWidth)
    // Spec arithmetic corrected in round 1: 1440 - 360 - 520 = 560, not > 720.
    let map = 1440 - PaneLayout.sidebarMaxWidth - PaneLayout.detailMaxWidth
    #expect(map > PaneLayout.detailMaxWidth)
    #expect(map > PaneLayout.sidebarMaxWidth)
}
