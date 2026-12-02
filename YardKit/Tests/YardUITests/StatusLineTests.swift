// StatusLineTests.swift — the status line under the map (#0610): the last
// journal operation it names, and the counts the header strip carried that
// moved to the Uncommitted Changes row. #0614: what an action did, with
// Undo, and after an undo "Undid … · Redo ⇧⌘Z".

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
                == StatusLineMessage(text: "Last: Fixup", link: .undo))
        #expect(StatusLine.lastOperation(in: listing(undoTarget: stageID))
                == StatusLineMessage(text: "Last: Stage", link: .undo))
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

    /// #0614: the fallback links Undo — except for a step no restore can
    /// take back, where Edit ▸ Undo is disabled too.
    @Test func theLastOperationLinksUndoUnlessItCanNeverBeUndone() {
        #expect(StatusLine.lastOperation(in: listing(undoTarget: fixupID))?.linkTitle == "Undo")
        let pushID = JournalEntryID("01DDDDDDDDDDDDDDDDDDDDDDDD")!
        let pushed = JournalList.Listing(
            items: [item(pushID, operation: "push")], foreignRefs: [],
            state: JournalChain.State(
                cursor: nil, undoTarget: pushID, redoTarget: nil, protectedIDs: []))
        #expect(StatusLine.lastOperation(in: pushed) == StatusLineMessage(text: "Last: Push"))
    }

    @Test func journalTitlesNameAnOperationWithoutAVerb() {
        #expect(JournalMenuTitles.name(of: "fixup") == "Fixup")
        #expect(JournalMenuTitles.name(of: "stash") == "Stash Changes")
        #expect(JournalMenuTitles.name(of: "checkpoint") == nil)
        #expect(JournalMenuTitles.name(of: nil) == nil)
    }
}

/// #0614: the window's own note, and the words it uses.
@Suite("StatusLine note")
struct StatusLineNoteTests {
    private let fixupID = JournalEntryID("01AAAAAAAAAAAAAAAAAAAAAAAA")!
    private let stageID = JournalEntryID("01BBBBBBBBBBBBBBBBBBBBBBBB")!

    private func listing(undoTarget: JournalEntryID) -> JournalList.Listing {
        let items = [(fixupID, "fixup"), (stageID, "stage")].map { id, operation in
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
        return JournalList.Listing(
            items: items, foreignRefs: [],
            state: JournalChain.State(
                cursor: nil, undoTarget: undoTarget, redoTarget: nil, protectedIDs: []))
    }

    private func commit(_ oid: String, _ subject: String, parent: String?) -> CommitLogEntry {
        CommitLogEntry(
            oid: oid, parents: parent.map { [$0] } ?? [], author: "A", refs: "",
            signatureStatus: .noSig, message: "\(subject)\n", trailers: [])
    }

    private var history: [CommitLogEntry] {
        [commit("c3", "Record round cost", parent: "c2"),
         commit("c2", "Banner keeps its Reminder", parent: "c1"),
         commit("c1", "Initial", parent: nil)]
    }

    /// The note shows while the journal reads the state it was written
    /// against; once anything else moves the chain the line falls back to
    /// the journal's own name for the step Undo would take.
    @Test func theNoteShowsOnlyWhileTheJournalStateIsTheOneItLeft() {
        let fixedUp = listing(undoTarget: fixupID)
        let note = StatusLineNote(
            message: StatusLineMessage(text: "Fixed up “A” into “B”", link: .undo),
            state: fixedUp.state)
        #expect(StatusLine.message(note: note, listing: fixedUp) == note.message)
        #expect(StatusLine.message(note: note, listing: listing(undoTarget: stageID))
                == StatusLineMessage(text: "Last: Stage", link: .undo))
        #expect(StatusLine.message(note: nil, listing: fixedUp)
                == StatusLineMessage(text: "Last: Fixup", link: .undo))
        #expect(StatusLine.message(note: note, listing: nil) == nil)
    }

    /// The design review's wording: the fixed-up commit, then its parent.
    @Test func fixupNamesTheCommitAndItsParent() {
        #expect(StatusLine.done(.fixupIntoParent(commit: "c3"), head: "c3", history: history)
                == "Fixed up “Record round cost” into “Banner keeps its Reminder”")
        #expect(StatusLine.done(.squashIntoParent(message: "m"), head: "c3", history: history)
                == "Squashed “Record round cost” into “Banner keeps its Reminder”")
    }

    @Test func otherActionsNameWhatTheyActedOn() {
        #expect(StatusLine.done(.delete(commit: "c2"), head: "c3", history: history)
                == "Deleted “Banner keeps its Reminder”")
        #expect(StatusLine.done(.swapWithParent(commit: "c3", parent: "c2"), head: "c3", history: history)
                == "Moved “Record round cost” below “Banner keeps its Reminder”")
        #expect(StatusLine.done(.createBranch(name: "topic", start: "c3"), head: "c3", history: history)
                == "Created branch “topic”")
        // Outside the loaded history: the short oid, and no parent to name.
        #expect(StatusLine.done(.fixupIntoParent(commit: "0123456789abcdef"), head: "c3", history: history)
                == "Fixed up “0123456” into its parent")
    }

    @Test func undoLinksRedoAndRedoLinksUndo() {
        #expect(StatusLine.undid(operation: "fixup") == StatusLineMessage(text: "Undid Fixup", link: .redo))
        #expect(StatusLine.undid(operation: "fixup").linkTitle == "Redo ⇧⌘Z")
        #expect(StatusLine.redid(operation: "fixup") == StatusLineMessage(text: "Redid Fixup", link: .undo))
        #expect(StatusLine.undid(operation: nil).text == "Undid the last step")
        // #0650: Stash & Undo says where the later changes went.
        #expect(StatusLine.undid(operation: "fixup", keptInStash: true)
                == StatusLineMessage(text: "Undid Fixup · your later changes are in a stash", link: .redo))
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
