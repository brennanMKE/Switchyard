// StatusLineTests.swift — the status line under the map (#0610): the last
// journal operation it names, and the counts the header strip carried that
// moved to the Uncommitted Changes row.

import Foundation
import Testing
import YardGit
@testable import YardUI

@Suite("StatusLine")
struct StatusLineTests {

    private let fixupID = JournalEntryID("01AAAAAAAAAAAAAAAAAAAAAAAA")!
    private let stageID = JournalEntryID("01BBBBBBBBBBBBBBBBBBBBBBBB")!

    private func item(_ id: JournalEntryID, operation: String) -> JournalList.Item {
        JournalList.Item(
            entry: JournalAnchor.Entry(id: id, commit: String(repeating: "0", count: 40)),
            metadata: JournalEntryMetadata(
                id: id, operation: operation, timestamp: Date(timeIntervalSince1970: 0),
                worktree: JournalEntryMetadata.Worktree(name: nil, path: "/repo"),
                captured: JournalEntryMetadata.Captured(
                    refs: true, head: true, index: .tree,
                    worktree: .notCaptured, untracked: false)),
            defect: nil, position: .history)
    }

    private func listing(undoTarget: JournalEntryID?) -> JournalList.Listing {
        JournalList.Listing(
            items: [item(fixupID, operation: "fixup"), item(stageID, operation: "stage")],
            foreignRefs: [],
            state: JournalChain.State(
                cursor: nil, undoTarget: undoTarget, redoTarget: nil, protectedIDs: []))
    }

    /// The entry Undo would restore names the line's message — not the
    /// newest entry in the listing.
    @Test func lastOperationNamesTheEntryUndoWouldRestore() {
        #expect(StatusLine.lastOperation(in: listing(undoTarget: fixupID))
                == StatusLineMessage(text: "Last: Fixup"))
        #expect(StatusLine.lastOperation(in: listing(undoTarget: stageID))
                == StatusLineMessage(text: "Last: Stage"))
    }

    /// Nothing to undo, no journal, or an operation with no display name:
    /// no message at all, never "Last: " with nothing after it.
    @Test func noUndoTargetOrAnUnnamedOperationShowsNoMessage() {
        #expect(StatusLine.lastOperation(in: listing(undoTarget: nil)) == nil)
        #expect(StatusLine.lastOperation(in: nil) == nil)
        let checkpointID = JournalEntryID("01CCCCCCCCCCCCCCCCCCCCCCCC")!
        let unnamed = JournalList.Listing(
            items: [item(checkpointID, operation: "checkpoint")], foreignRefs: [],
            state: JournalChain.State(
                cursor: nil, undoTarget: checkpointID, redoTarget: nil, protectedIDs: []))
        #expect(StatusLine.lastOperation(in: unnamed) == nil)
    }

    /// #0610 fills only the text; the link is #0614's slot.
    @Test func theLastOperationCarriesNoLinkYet() {
        #expect(StatusLine.lastOperation(in: listing(undoTarget: fixupID))?.linkTitle == nil)
    }

    @Test func journalTitlesNameAnOperationWithoutAVerb() {
        #expect(JournalMenuTitles.name(of: "fixup") == "Fixup")
        #expect(JournalMenuTitles.name(of: "stash") == "Stash Changes")
        #expect(JournalMenuTitles.name(of: "checkpoint") == nil)
        #expect(JournalMenuTitles.name(of: nil) == nil)
    }
}

/// #0610: the header strip's staged / unstaged / untracked counts, now on
/// the Uncommitted Changes row.
@Suite("WorkingChangesRow counts")
struct WorkingChangesRowCountsTests {
    @Test func theRowListsEachNonZeroCountInOrder() {
        #expect(WorkingChangesRow.countText(fileCount: 4, staged: 1, unstaged: 2, untracked: 1)
                == "1 staged · 2 unstaged · 1 untracked")
        #expect(WorkingChangesRow.countText(fileCount: 2, staged: 0, unstaged: 0, untracked: 2)
                == "2 untracked")
        #expect(WorkingChangesRow.countText(fileCount: 3, staged: 3, unstaged: 0, untracked: 0)
                == "3 staged")
    }

    /// A clean tree says so whatever the counts claim, and a listed file
    /// the three counts miss (a conflict) still reads as a changed file.
    @Test func cleanAndUncountedFallBackToTheFileCount() {
        #expect(WorkingChangesRow.countText(fileCount: 0, staged: 0, unstaged: 0, untracked: 0)
                == "Working tree clean")
        #expect(WorkingChangesRow.countText(fileCount: 1, staged: 0, unstaged: 0, untracked: 0)
                == "1 changed file")
    }
}
