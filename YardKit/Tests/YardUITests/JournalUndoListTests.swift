// JournalUndoListTests.swift — #0623: the toolbar Undo button's list.
//
// The row derivation and titles are pure values, tested over a hand-built
// listing; the multi-step undo a row runs is tested against a real fixture
// through the public loader (`loadJournalListing`, `undoJournal(at:steps:)`),
// including the #0622 refusal that a 2-step undo must surface unchanged.

import Foundation
import Testing
import YardGit
import YardUI

@Suite("JournalUndoList rows")
struct JournalUndoListRowTests {
    private let t0 = Date(timeIntervalSince1970: 1_000_000)

    private func id(_ letter: Character) -> JournalEntryID {
        JournalEntryID("01" + String(repeating: letter, count: 24))!
    }

    private func item(_ letter: Character, _ operation: String, position: JournalList.ChainPosition?,
                      agent: String? = nil, label: String? = nil, minutesAgo: Double = 0,
                      traversal: Bool = false) -> JournalList.Item {
        let entryID = id(letter)
        return JournalList.Item(
            entry: JournalAnchor.Entry(id: entryID, commit: String(repeating: "0", count: 40)),
            metadata: JournalEntryMetadata(
                id: entryID, operation: operation, label: label,
                timestamp: t0.addingTimeInterval(-minutesAgo * 60),
                worktree: JournalEntryMetadata.Worktree(name: nil, path: "/repo"),
                captured: JournalEntryMetadata.Captured(
                    refs: true, head: true, index: .tree, worktree: .notCaptured, untracked: false),
                agent: agent.map { JournalEntryMetadata.Agent(name: $0, session: nil) },
                traversal: traversal ? JournalChain.Traversal(restored: entryID, resultingPosition: entryID) : nil),
            defect: nil, position: position)
    }

    private func listing(_ items: [JournalList.Item], cursor: JournalEntryID? = nil,
                         undoTarget: JournalEntryID?) -> JournalList.Listing {
        JournalList.Listing(items: items, foreignRefs: [], state: JournalChain.State(
            cursor: cursor, undoTarget: undoTarget, redoTarget: nil, protectedIDs: []))
    }

    @Test func historyEntriesNewestFirstWithStepCountsAgentAndSubject() {
        let rows = JournalUndoList.rows(in: listing([
            item("A", "commit", position: .history, label: "Work log: review row", minutesAgo: 6),
            item("B", "stage", position: .history, agent: "claude-code"),
            item("C", "fixup", position: .history),
        ], undoTarget: id("C")))
        #expect(rows.map(\.operation) == ["fixup", "stage", "commit"])
        #expect(rows.map(\.steps) == [1, 2, 3])
        #expect(rows.map(\.actor) == ["you", "claude-code", "you"])
        #expect(rows.map(\.subject) == [nil, nil, "Work log: review row"])
        #expect(rows.allSatisfy { !$0.blocked })
    }

    /// Only what undo walks: no cursor entry, redo tail, traversal, other
    /// worktree or defective entry — so row N really is N steps.
    @Test func onlyTheUndoWalkIsListed() {
        let rows = JournalUndoList.rows(in: listing([
            item("A", "commit", position: .history),
            item("B", "stage", position: .otherWorktree),
            item("C", "fixup", position: .cursor),
            item("D", "undo", position: .traversal, traversal: true),
            item("E", "drop", position: .redoTail),
        ], cursor: id("C"), undoTarget: id("A")))
        #expect(rows.map(\.id) == [id("A")])
        #expect(rows.map(\.steps) == [1])
    }

    @Test func aPushIsTheLastRowAndIsBlocked() {
        let rows = JournalUndoList.rows(in: listing([
            item("A", "commit", position: .history),
            item("B", "push", position: .history),
            item("C", "pull", position: .history),
        ], undoTarget: id("C")))
        #expect(rows.map(\.operation) == ["pull", "push"])
        #expect(rows.map(\.blocked) == [false, true])
    }

    @Test func aRemoteRenameStopsTheListToo() {
        let rows = JournalUndoList.rows(in: listing([
            item("A", "commit", position: .history),
            item("B", "remote-rename", position: .history),
        ], undoTarget: id("B")))
        #expect(rows.map(\.blocked) == [true])
    }

    @Test func theListIsCappedAtTheLimit() {
        let items = ["A", "B", "C", "D"].map { item(Character($0), "stage", position: .history) }
        #expect(JournalUndoList.rows(in: listing(items, undoTarget: id("D")), limit: 2).map(\.steps) == [1, 2])
        #expect(JournalUndoList.rows(in: nil).isEmpty)
    }

    @Test func agesReadShort() {
        #expect(JournalUndoList.age(of: t0, now: t0.addingTimeInterval(59)) == "just now")
        #expect(JournalUndoList.age(of: t0, now: t0.addingTimeInterval(-30)) == "just now")
        #expect(JournalUndoList.age(of: t0, now: t0.addingTimeInterval(6 * 60)) == "6 min")
        #expect(JournalUndoList.age(of: t0, now: t0.addingTimeInterval(3600 + 59)) == "1 h")
        #expect(JournalUndoList.age(of: t0, now: t0.addingTimeInterval(3 * 86400)) == "3 d")
    }

    @Test func titlesSayWhatChoosingTheRowDoes() {
        func row(_ steps: Int, _ operation: String, subject: String? = nil, actor: String = "you",
                 blocked: Bool = false) -> JournalUndoRow {
            JournalUndoRow(id: id("A"), steps: steps, operation: operation, subject: subject,
                           timestamp: t0, actor: actor, blocked: blocked)
        }
        let now = t0.addingTimeInterval(6 * 60)
        #expect(JournalUndoList.title(of: row(1, "fixup"), now: t0) == "Fixup · just now · you")
        #expect(JournalUndoList.title(of: row(2, "commit", subject: "Work log"), now: now)
                == "Commit “Work log” · 6 min · you — Undo 2 steps")
        #expect(JournalUndoList.title(of: row(3, "stage", actor: "claude-code"), now: now)
                == "Stage · 6 min · claude-code — Undo 3 steps")
        #expect(JournalUndoList.title(of: row(4, "push", blocked: true), now: now)
                == "Push · 6 min · you — Undo stops here")
        #expect(JournalUndoList.title(of: row(2, "checkpoint"), now: t0) == "checkpoint · just now · you — Undo 2 steps")
    }
}

@Suite("JournalUndoList undo steps")
struct JournalUndoListStepsTests {
    private func staged(_ path: String) throws -> [String] {
        try GitProcess().run(["diff", "--cached", "--name-only"], workingDirectory: path).lines
    }

    /// Two stages, then the list's second row: one call undoes both.
    @Test func undoingTwoStepsFromTheListRestoresBoth() async throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        let path = repo.url.path
        try repo.writeUntracked(["one.txt": "1\n", "two.txt": "2\n"])
        try stagePaths(["one.txt"], at: path)
        try stagePaths(["two.txt"], at: path)

        let rows = JournalUndoList.rows(in: try await loadJournalListing(at: path))
        #expect(rows.map(\.operation) == ["stage", "stage"])
        #expect(rows.map(\.steps) == [1, 2])

        let reports = try await undoJournal(at: path, steps: rows[1].steps)
        #expect(reports.count == 2)
        #expect(try staged(path) == [])
        let after = try await loadJournalListing(at: path)
        #expect(JournalUndoList.rows(in: after).isEmpty)
        #expect(after.state.redoTarget != nil)
    }

    /// #0622's refusal reaches the caller unchanged, and nothing moves.
    @Test func aTwoStepUndoRefusesToOverwriteLaterEdits() async throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        let path = repo.url.path
        try repo.writeUntracked(["one.txt": "1\n", "two.txt": "2\n"])
        try stagePaths(["one.txt"], at: path)
        try stagePaths(["two.txt"], at: path)
        try repo.writeUntracked(["one.txt": "edited after\n"])

        await #expect(throws: JournalRestore.Error.laterChangesWouldBeOverwritten(paths: ["one.txt"])) {
            _ = try await undoJournal(at: path, steps: 2)
        }
        #expect(try staged(path) == ["one.txt", "two.txt"])
        #expect(try String(contentsOfFile: path + "/one.txt", encoding: .utf8) == "edited after\n")
    }
}
