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
import AppKit
import SwiftUI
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

/// #0792: the window's split structure, built with the same modifiers
/// ContentView uses, hosted at `width` -- returns [sidebar, map, detail].
@MainActor
private func paneWidths(at width: CGFloat) -> [CGFloat] {
    let view = HSplitView {
        Color.clear.sidePane(minWidth: PaneLayout.sidebarMinWidth, maxWidth: PaneLayout.sidebarMaxWidth)
        HSplitView {
            Color.clear.mainPane(minWidth: PaneLayout.historyMinWidth)
            Color.clear.sidePane(minWidth: PaneLayout.detailMinWidth, maxWidth: PaneLayout.detailMaxWidth)
        }
        .mainPane(minWidth: PaneLayout.historyMinWidth + PaneLayout.detailMinWidth)
    }
    let host = NSHostingView(rootView: view)
    host.frame = NSRect(x: 0, y: 0, width: width, height: 600)
    host.layoutSubtreeIfNeeded()
    func splits(in view: NSView) -> [NSSplitView] {
        ((view as? NSSplitView).map { [$0] } ?? []) + view.subviews.flatMap(splits(in:))
    }
    let found = splits(in: host)
    guard found.count == 2 else { return [] }
    return [found[0].arrangedSubviews[0].frame.width,
            found[1].arrangedSubviews[0].frame.width,
            found[1].arrangedSubviews[1].frame.width]
}

@Test("#0792: the side columns open at their minimums and the map takes the rest", arguments: [1024.0, 1400.0, 1920.0])
@MainActor
func mapTakesTheWidth(width: Double) throws {
    let w = paneWidths(at: CGFloat(width))
    try #require(w.count == 3, "found no nested split views")
    #expect(abs(w[0] - PaneLayout.sidebarMinWidth) < 1, "sidebar \(w[0]) at \(width)")
    #expect(abs(w[2] - PaneLayout.detailMinWidth) < 1, "detail \(w[2]) at \(width)")
    #expect(w[1] > CGFloat(width) - PaneLayout.sidebarMinWidth - PaneLayout.detailMinWidth - 10, "map \(w[1]) at \(width)")
}
