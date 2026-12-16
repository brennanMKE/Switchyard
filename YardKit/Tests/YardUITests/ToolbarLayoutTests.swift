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

    private func required(_ state: WhereAmI?, _ label: ToolbarLayout.LabelMode) -> CGFloat {
        ToolbarLayout.requiredWidth(state: state, remotes: ["origin"], remoteLabel: label)
    }

    /// spike-0633's toolbar-repo: remote-main, 1 ahead and 1 behind origin.
    @Test func theVMFixtureFitsAtTheMinimumWidthAndAt1024() {
        for width in [PaneLayout.windowMinWidth, 1024] {
            #expect(ToolbarLayout.fits(windowWidth: width, state: state(), remotes: ["origin"]),
                    "needs \(required(state(), .iconOnly)) of \(ToolbarLayout.availableWidth(windowWidth: width))")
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

    /// #0794: the toolbar reads branch, status, network, journal; Undo and
    /// Redo are adjacent with the Recent Operations menu after them; and
    /// there is no Open… item.
    @Test func theToolbarReadsBranchStatusNetworkJournal() {
        #expect(ToolbarLayout.Item.allCases.map(\.rawValue)
                == ["branch", "status", "fetch", "pull", "push", "undo", "redo", "recentOperations"])
        #expect(ToolbarLayout.groups.flatMap { $0 } == ToolbarLayout.Item.allCases)
        #expect(ToolbarLayout.groups == [
            [.branch], [.status], [.fetch, .pull, .push], [.undo, .redo, .recentOperations],
        ])
        #expect(ToolbarLayout.group(of: .fetch) < ToolbarLayout.group(of: .undo))
        #expect(ToolbarLayout.group(of: .status) == ToolbarLayout.group(of: .branch) + 1)
    }

    /// #0794: the status is the one item with no glass, and Undo and Redo
    /// keep their step names as titles (round 2: icon-only AX labels are
    /// unreliable).
    @Test func theStatusIsPlainAndTheJournalIsTitled() {
        #expect(ToolbarLayout.plainItems == [.status])
        #expect(ToolbarLayout.journalLabel == .titleAndIcon)
    }

    /// #0794 round 2: long Undo/Redo step names are in the budget, and the
    /// network titles give way before anything overflows.
    @Test func longJournalTitlesDropTheNetworkTitlesFirst() {
        let short = state(branch: "main", upstream: "origin/main")
        let undo = "Undo Fixup with Parent", redo = "Redo Fixup with Parent"
        let available = ToolbarLayout.availableWidth(windowWidth: PaneLayout.windowMinWidth)
        let titled = ToolbarLayout.requiredWidth(state: short, remotes: ["origin"], remoteLabel: .titleAndIcon,
                                                 undoTitle: undo, redoTitle: redo)
        let icons = ToolbarLayout.requiredWidth(state: short, remotes: ["origin"], remoteLabel: .iconOnly,
                                                undoTitle: undo, redoTitle: redo)
        // Measured budget at the minimum width (900): available 644; with
        // these titles the toolbar needs ~712 with network icons and ~837
        // titled, so the network titles go first: `.iconOnly`.
        #expect(ToolbarLayout.remoteLabel(windowWidth: PaneLayout.windowMinWidth, state: short, remotes: ["origin"],
                                          undoTitle: undo, redoTitle: redo) == .iconOnly,
                "titled \(titled) icons \(icons) available \(available)")
        for width in stride(from: PaneLayout.windowMinWidth, through: 1280, by: 20) {
            #expect(ToolbarLayout.fits(windowWidth: width, state: short, remotes: ["origin"],
                                       undoTitle: undo, redoTitle: redo), "overflows at \(width)")
        }
    }

    /// #0794: Fetch, Pull and Push are titled wherever the VM fixture's
    /// toolbar has room for it. Round 2: with titled Undo/Redo and
    /// "Pull ↓1"/"Push ↑1" titles the fixture needs ~704 pt titled, over
    /// the 644 available at the minimum width, so titles start at 1024.
    @Test func theNetworkButtonsAreTitledWhenThereIsRoom() {
        #expect(ToolbarLayout.remoteLabel(windowWidth: PaneLayout.windowMinWidth, state: state(), remotes: ["origin"])
                == .iconOnly)
        for width: CGFloat in [1024, 1280] {
            #expect(ToolbarLayout.remoteLabel(windowWidth: width, state: state(), remotes: ["origin"])
                    == .titleAndIcon, "icons alone at \(width)")
        }
        // Titles cost width: the choice is the budget's, not a constant.
        #expect(required(state(), .titleAndIcon) > required(state(), .iconOnly) + 100)
    }

    /// #0794: a long branch name gives the titles up before anything
    /// overflows: icons alone at the minimum width, titles again at 1024,
    /// and it fits at every width between the minimum and 1280.
    @Test func aLongBranchNameDropsTheTitlesBeforeItOverflows() {
        let long = state(branch: "feature/toolbar-redesign-0794", upstream: "origin/feature/toolbar-redesign-0794")
        let available = ToolbarLayout.availableWidth(windowWidth: PaneLayout.windowMinWidth)
        #expect(required(long, .titleAndIcon) > available)
        #expect(required(long, .iconOnly) <= available)
        #expect(ToolbarLayout.remoteLabel(windowWidth: PaneLayout.windowMinWidth, state: long, remotes: ["origin"])
                == .iconOnly)
        #expect(ToolbarLayout.remoteLabel(windowWidth: 1024, state: long, remotes: ["origin"]) == .titleAndIcon)
        for width in stride(from: PaneLayout.windowMinWidth, through: 1280, by: 20) {
            #expect(ToolbarLayout.fits(windowWidth: width, state: long, remotes: ["origin"]), "overflows at \(width)")
        }
    }

    /// #0740: the spacers between the groups are part of the budget.
    @Test func theGroupSpacersAreCounted() {
        let spacers = CGFloat(ToolbarLayout.groups.count - 1) * ToolbarLayout.groupSpacing
        #expect(spacers > 0)
        #expect(required(state(), .iconOnly)
                - ToolbarLayout.itemsWidth(state: state(), remotes: ["origin"], remoteLabel: .iconOnly) == spacers)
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

    /// #0794: the status has a width only when there is a status.
    @Test func aDetachedHeadHasNoStatusItem() {
        let detached = state(branch: nil, upstream: nil, ahead: nil, behind: nil)
        let onBranch = state(branch: "Detached at 60e5d55", upstream: nil, ahead: nil, behind: nil)
        #expect(ToolbarLayout.statusText(for: detached, remotes: ["origin"]) == nil)
        let status = ("no upstream" as NSString).size(withAttributes: [.font: ToolbarLayout.statusFont]).width
            + 2 * ToolbarLayout.statusHorizontalPadding
        #expect(abs(required(onBranch, .iconOnly) - required(detached, .iconOnly) - status) < 0.01)
    }

    /// #0794: the network buttons' symbols are plain arrows, and their
    /// help says what a click does, led by the title with its count.
    @Test func theNetworkButtonsSayWhatTheyDo() {
        #expect(RemoteOperation.fetch.systemImage == "arrow.triangle.2.circlepath")
        #expect(RemoteOperation.pull.systemImage == "arrow.down")
        #expect(RemoteOperation.push.systemImage == "arrow.up")
        let pull = ToolbarBranchStatus.buttonTitle(.pull, for: state(ahead: 0, behind: 3))
        #expect(RemoteOperation.pull.help(title: pull)
                == "Pull ↓3 — bring the upstream’s new commits into this branch.")
        for operation in RemoteOperation.allCases {
            #expect(operation.help(title: operation.title).hasPrefix(operation.title + " — "))
        }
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

