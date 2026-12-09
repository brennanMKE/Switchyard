// ComposerActionsLayoutTests.swift — the composer's buttons stay one line (#0699)
//
// At the default 1024-pt window the map's Detail pane is 280 pt, 264 inside
// the composer's padding, and the composer's row wrapped "Fix Up into Earlier
// Commits…" and "Stash Changes…" one or two letters per line. These host the
// real row in an NSHostingController at that width and check its height is a few
// whole lines of buttons, not a column of letters.

import AppKit
import SwiftUI
import Testing
@testable import YardUI

@MainActor
@Suite("ComposerActionsLayout")
struct ComposerActionsLayoutTests {

    /// The composer's width in the map's Detail pane at 1024 pt:
    /// `PaneLayout.detailMinWidth` less `commitArea`'s 8-pt padding each side.
    private static let detailPaneWidth = PaneLayout.detailMinWidth - 16

    /// The row as `WorkingChangesView.commitArea` builds it, with the menus'
    /// titles and modifiers.
    private func row() -> some View {
        ComposerActionsRow(
            absorbBlockedReason: nil, stashBlockedReason: nil, isBusy: false,
            fixUp: {}, stash: {}
        ) {
            Menu("Recent Messages") {}.menuStyle(.borderlessButton).controlSize(.small).fixedSize()
            Menu("Co-Author") {}.menuStyle(.borderlessButton).controlSize(.small).fixedSize()
        }
    }

    /// `view`'s height when it is offered `width`.
    private func height(of view: some View, width: CGFloat) -> CGFloat {
        let hosting = NSHostingController(rootView: view)
        return hosting.sizeThatFits(in: CGSize(width: width, height: 10_000)).height
    }

    /// The height of one line of small borderless buttons.
    private func oneLine() -> CGFloat {
        height(of: Button("Stash Changes…") {}.buttonStyle(.borderless).controlSize(.small).fixedSize(),
               width: 10_000)
    }

    @Test func theButtonsAreWholeLinesInTheDetailPaneAt1024() {
        let line = oneLine()
        #expect(line > 0)
        let rowHeight = height(of: row(), width: Self.detailPaneWidth)
        // Four items in 264 pt need at most three lines; a title wrapped per
        // letter is eight or more.
        let threeLines = 3 * line + 2 * ComposerActionsLayout.lineSpacing
        #expect(rowHeight <= threeLines + 1,
                "the row is \(rowHeight) pt tall at \(Self.detailPaneWidth) pt; three lines is \(threeLines)")
    }

    @Test func theRowIsOneLineWhenItFits() {
        let line = oneLine()
        let rowHeight = height(of: row(), width: 1000)
        #expect(rowHeight <= line + 1, "the row is \(rowHeight) pt tall at 1000 pt; one line is \(line)")
    }

    @Test func linesBreakBetweenWholeItems() {
        #expect(ComposerActionsLayout.lines(widths: [100, 70, 160, 90], maxWidth: 264, spacing: 8)
                == [0..<2, 2..<4])
        #expect(ComposerActionsLayout.lines(widths: [100, 70, 160, 90], maxWidth: 1000, spacing: 8)
                == [0..<4])
        // Wider than the line: alone, never split.
        #expect(ComposerActionsLayout.lines(widths: [300, 50], maxWidth: 264, spacing: 8)
                == [0..<1, 1..<2])
        #expect(ComposerActionsLayout.lines(widths: [], maxWidth: 264).isEmpty)
    }
}
