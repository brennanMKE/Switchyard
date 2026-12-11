// ToolbarLayoutTests.swift — the toolbar fits without an overflow menu (#0653)
//
// The M10 milestone-end VM run found #0633's toolbar wider than the
// window: Pull, Push and Open… in the » menu. These add up the toolbar's
// measured widths (`ToolbarLayout`) for the VM fixture's states and fail
// when the toolbar outgrows the window again — restoring #0633's titled
// network buttons, titled Open… and status sentence needs 905 pt where
// 768 is available at 1024.

import AppKit
import SwiftUI
import Testing
import YardGit
@testable import YardUI

@Suite("ToolbarLayout")
struct ToolbarLayoutTests {

    private func state(
        branch: String? = "remote-main",
        upstream: String? = "origin/remote-main",
        ahead: Int? = 1,
        behind: Int? = 1
    ) -> WhereAmI {
        WhereAmI(
            branch: branch, upstream: upstream, ahead: ahead, behind: behind,
            isMidRebase: false, isMidMerge: false, isMidCherryPick: false,
            isMidRevert: false, stashCount: 0, untrackedCount: 0, unstagedCount: 0,
            stagedCount: 0, hasConflicts: false, conflictCount: 0,
            headOID: "60e5d55", rawHead: "60e5d55")
    }

    /// spike-0633's toolbar-repo: remote-main, 1 ahead and 1 behind origin.
    @Test func theVMFixtureFitsAtTheMinimumWidthAndAt1024() {
        for width in [PaneLayout.windowMinWidth, 1024] {
            #expect(ToolbarLayout.fits(windowWidth: width, state: state(), remotes: ["origin"]),
                    "needs \(ToolbarLayout.requiredWidth(state: state(), remotes: ["origin"], undoTitle: "Undo", redoTitle: "Redo")) of \(ToolbarLayout.availableWidth(windowWidth: width))")
        }
    }

    /// The other states the spikes open on: in sync, no upstream, detached.
    @Test func everySyncStateOfMainFitsAtTheMinimumWidth() {
        let states = [
            state(branch: "main", upstream: "origin/main", ahead: 0, behind: 0),
            state(branch: "main", upstream: nil, ahead: nil, behind: nil),
            state(branch: nil, upstream: nil, ahead: nil, behind: nil),
        ]
        for state in states {
            #expect(ToolbarLayout.fits(windowWidth: PaneLayout.windowMinWidth, state: state, remotes: ["origin"]))
        }
        #expect(ToolbarLayout.fits(windowWidth: PaneLayout.windowMinWidth, state: nil, remotes: []))
    }

    /// Undo and Redo keep their step names (guide §11 decision 50): the
    /// longest one either can show still fits at 1024.
    @Test func theLongestUndoOrRedoTitleFitsAt1024() {
        let operations = JournalMenuTitles.operations
        let titles = operations.map { JournalMenuTitles.undo(operation: $0) }
            + operations.map { JournalMenuTitles.redo(operation: $0) }
        #expect(!titles.isEmpty)
        let fixture = state(branch: "toolbar-side", upstream: nil, ahead: nil, behind: nil)
        for title in titles {
            #expect(ToolbarLayout.fits(windowWidth: 1024, state: fixture, remotes: ["origin"],
                                       undoTitle: title, redoTitle: "Redo"), "“\(title)” overflows")
            #expect(ToolbarLayout.fits(windowWidth: 1024, state: fixture, remotes: ["origin"],
                                       undoTitle: "Undo", redoTitle: title), "“\(title)” overflows")
        }
    }

    /// #0740: Undo, Recent Operations and Redo are one group; Fetch, Pull
    /// and Push another; the branch control and Open… stand alone — and
    /// every item appears once, in toolbar order.
    @Test func theJournalAndTheNetworkButtonsAreSeparateGroups() {
        #expect(ToolbarLayout.groups.flatMap { $0 } == ToolbarLayout.Item.allCases)
        let journal = ToolbarLayout.group(of: .undo)
        #expect(ToolbarLayout.groups[journal] == [.undo, .recentOperations, .redo])
        let network = ToolbarLayout.group(of: .fetch)
        #expect(ToolbarLayout.groups[network] == [.fetch, .pull, .push])
        #expect(journal != network)
        #expect(ToolbarLayout.groups[ToolbarLayout.group(of: .branch)] == [.branch])
        #expect(ToolbarLayout.groups[ToolbarLayout.group(of: .open)] == [.open])
    }

    /// #0740: the spacers between the groups are part of the budget.
    @Test func theGroupSpacersAreCounted() {
        let spacers = CGFloat(ToolbarLayout.groups.count - 1) * ToolbarLayout.groupSpacing
        #expect(spacers > 0)
        let required = ToolbarLayout.requiredWidth(state: state(), remotes: ["origin"], undoTitle: "Undo", redoTitle: "Redo")
        #expect(required - ToolbarLayout.itemsWidth(state: state(), remotes: ["origin"], undoTitle: "Undo", redoTitle: "Redo") == spacers)
    }

    /// The status the toolbar shows is the compact form; the sentence is
    /// what accessibility and the spikes read.
    @Test func theToolbarShowsTheCompactStatus() {
        #expect(ToolbarLayout.statusText(for: state(), remotes: ["origin"]) == "↑1 ↓1")
        #expect(ToolbarBranchStatus.compactSyncText(for: state(ahead: 2, behind: 0)) == "↑2")
        #expect(ToolbarBranchStatus.compactSyncText(for: state(ahead: 0, behind: 3)) == "↓3")
        #expect(ToolbarBranchStatus.compactSyncText(for: state(ahead: 0, behind: 0)) == "in sync")
        #expect(ToolbarBranchStatus.compactSyncText(for: state(upstream: nil, ahead: nil, behind: nil))
                == "no upstream")
        #expect(ToolbarBranchStatus.compactSyncText(for: state(branch: nil, upstream: nil)) == nil)
    }

    /// The widths are the VM dump's: #0633's toolbar (titled Fetch/Pull/
    /// Push and Open…, the status sentence) did not fit at 1024, and the
    /// budget says so — the arithmetic the other tests rely on is not
    /// trivially true.
    @Test func the0633ToolbarWouldNotHaveFit() {
        let sentence = ToolbarBranchStatus.syncText(for: state(), remotes: ["origin"]) ?? ""
        let menu = width("remote-main", ToolbarLayout.buttonFont) + ToolbarLayout.branchMenuPadding
        let branchGroup = menu + ToolbarLayout.branchGroupPadding + width(sentence, ToolbarLayout.statusFont)
        // 293 in the dump.
        #expect(abs(branchGroup - 293) < 2)
        let titled = ["Undo", "Redo", "Fetch", "Pull ↓1", "Push ↑1", "Open…"]
            .map { width($0, ToolbarLayout.buttonFont) + ToolbarLayout.titledPadding }
            .reduce(0, +)
        let required = branchGroup + titled + ToolbarLayout.recentOperationsWidth
        #expect(required > ToolbarLayout.availableWidth(windowWidth: 1024))
    }

    private func width(_ text: String, _ font: NSFont) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: font]).width
    }
}

@MainActor
private final class FilterBox {
    var text = ""
}

/// #0653: typing in the sidebar's filter field writes the filter binding.
@MainActor
@Suite("SidebarFilterField")
struct SidebarFilterFieldTests {
    @Test func theFieldsActionCopiesItsTextIntoTheBinding() {
        let box = FilterBox()
        let binding = Binding(get: { box.text }, set: { box.text = $0 })
        let coordinator = SidebarFilterField.Coordinator(text: binding)
        let field = NSSearchField()
        field.stringValue = "feature"
        coordinator.searchFieldChanged(field)
        #expect(box.text == "feature")
        field.stringValue = ""
        coordinator.searchFieldChanged(field)
        #expect(box.text == "")
    }
}

