// JournalMenu.swift
//
// #0393: the Edit menu's Undo and Redo over the journal. The pure pieces —
// the operation-title map and the undoTarget/cursor derivation — live here
// so JournalMenuTests can reach them without scene machinery; the wiring
// (the focused target, `JournalCommands`) is the thin declaration surface,
// the same split CommitActionMenu.swift draws for the Commit menu.

import AppKit
import SwiftUI
import YardGit

/// The menu item titles, named after the operation that wrote the entry a
/// step would restore (#0393). Operation strings are display-only (#0034
/// decision 7); this map is exactly that decision's "this use".
public nonisolated enum JournalMenuTitles {
    /// The first six measured from each engine's `around` call, the rest
    /// named by M8 — the operation string each in-app action writes.
    private static let titles: [String: String] = [
        "reword": "Edit Message",
        "drop": "Delete Commit",
        "reorder": "Move Commit",
        "fixup": "Fixup",
        "squash": "Squash",
        "split": "Split",
        "absorb": "Absorb",
        "revert": "Revert",
        "cherry-pick": "Cherry-Pick",
        "merge": "Merge",
        "rebase-onto": "Rebase",
        "set-tip": "Set Branch Tip",
        "branch-create": "New Branch",
        "branch-rename": "Rename Branch",
        "branch-delete": "Delete Branch",
        "tag-create": "New Tag",
        "tag-delete": "Delete Tag",
        // #0441: the Changes view's three operations (guide §11 decision 30).
        "stage": "Stage",
        "unstage": "Unstage",
        "commit": "Commit",
        // #0456: the toolbar's network operations (guide §11 decision 32).
        "fetch": "Fetch",
        "pull": "Pull",
        "push": "Push",
        // #0465: the Changes view's Amend (guide §11 decision 33).
        "amend": "Amend",
        // #0470: the Changes view's Discard (guide §11 decision 34).
        "discard": "Discard",
        // #0494: the stash (guide §11 decision 36). Not "drop", which is
        // Delete Commit's.
        "stash": "Stash Changes",
        "stash-apply": "Apply Stash",
        "stash-pop": "Pop Stash",
        "stash-drop": "Drop Stash",
        // #0509: switching and checking out (guide §11 decision 38).
        // "tag-delete" above was mapped ahead of Tag.delete.
        "switch": "Switch Branch",
        "switch-track": "Check Out Branch",
        "switch-detach": "Check Out Commit",
        // #0530: remote management (guide §11 decision 41). Rename and
        // remove are never undone; their titles are for "Can’t Undo …".
        "prune": "Prune",
        "remote-rename": "Rename Remote",
        "remote-remove": "Remove Remote",
    ]

    /// #0653: every mapped operation string — ToolbarLayoutTests sizes the
    /// toolbar for the longest Undo and Redo titles.
    public static var operations: [String] {
        titles.keys.sorted()
    }

    /// "Undo <title>" for a mapped operation, plain "Undo" for anything
    /// else — an unknown operation string, or an entry whose metadata did
    /// not decode.
    public static func undo(operation: String?) -> String {
        // #0459: a push cannot be taken back, so the item says so.
        // #0530: nor a remote rename or removal.
        if JournalMenu.undoBlocked(operation: operation) { return title("Can’t Undo", operation: operation) }
        return title("Undo", operation: operation)
    }

    /// "Redo <title>" for a mapped operation, plain "Redo" otherwise.
    public static func redo(operation: String?) -> String {
        title("Redo", operation: operation)
    }

    /// #0610: the display name alone ("Fixup"), for the status line's last
    /// operation — nil for nil or an unmapped operation string.
    public static func name(of operation: String?) -> String? {
        operation.flatMap { titles[$0] }
    }

    private static func title(_ verb: String, operation: String?) -> String {
        guard let name = name(of: operation) else { return verb }
        return "\(verb) \(name)"
    }
}

/// The undoTarget/cursor derivation the titles read (#0393): undo restores
/// `state.undoTarget` — the pre-operation capture of the entry it names —
/// and redo replays forward onto `state.cursor`, read only when
/// `state.redoTarget` says a step exists.
public nonisolated enum JournalMenu {
    /// The operation of the entry `state.undoTarget` names, or nil when
    /// there is nothing to undo or the entry carries no metadata.
    public static func undoOperation(in listing: JournalList.Listing?) -> String? {
        guard let target = listing?.state.undoTarget else { return nil }
        return listing?.items.first { $0.entry.id == target }?.metadata?.operation
    }

    /// The operation of the entry `state.cursor` names, read only when
    /// `state.redoTarget` names a step — nil when there is nothing to redo
    /// or the cursor entry carries no metadata.
    public static func redoOperation(in listing: JournalList.Listing?) -> String? {
        guard listing?.state.redoTarget != nil, let cursor = listing?.state.cursor else {
            return nil
        }
        return listing?.items.first { $0.entry.id == cursor }?.metadata?.operation
    }

    /// #0459: whether Undo must stay disabled for the entry it would
    /// restore. Only a push: its entry is written after the push succeeds
    /// (`RemoteSync.push`), the remote already has the commits, and no local
    /// restore can take them back (guide §11 decision 32).
    ///
    /// #0530: and a remote rename or removal — the remote's configuration is
    /// in no journal entry, so no restore can put it back (guide §11
    /// decision 41).
    public static func undoBlocked(operation: String?) -> Bool {
        guard let operation else { return false }
        return operation == JournalUndo.pushOperation
            || JournalUndo.remoteChangeOperations.contains(operation)
    }

    /// #0613: why Undo is disabled, or nil when it is enabled — the
    /// toolbar button's help text. Nothing to undo first, then a step that
    /// can never be undone (#0459, #0530), then another operation running.
    public static func undoDisabledReason(operation: String?, hasStep: Bool, busy: Bool) -> String? {
        guard hasStep else { return "Nothing to undo" }
        if operation == JournalUndo.pushOperation {
            return "A push can’t be undone: the remote already has the commits"
        }
        if let operation, JournalUndo.remoteChangeOperations.contains(operation) {
            return "A remote rename or removal can’t be undone: the journal doesn’t record remote settings"
        }
        return busy ? "Another operation is running" : nil
    }

    /// #0613: why Redo is disabled, or nil when it is enabled.
    public static func redoDisabledReason(hasStep: Bool, busy: Bool) -> String? {
        guard hasStep else { return "Nothing to redo" }
        return busy ? "Another operation is running" : nil
    }

    /// #0448: whether Undo (or, with `redo`, Redo) belongs to text editing
    /// rather than the journal — true only while an `NSText` view (a field
    /// editor, a `TextEditor`) is the key window's first responder.
    /// #0570: and only while that view has a step to take. A focused editor
    /// with nothing to undo — the one ⌘↩ just emptied — must not swallow
    /// Undo Commit.
    @MainActor
    public static func routesToText(_ firstResponder: NSResponder?, redo: Bool = false) -> Bool {
        guard let text = firstResponder as? NSText, let undoManager = text.undoManager else {
            return false
        }
        return redo ? undoManager.canRedo : undoManager.canUndo
    }
}

/// What the menu bar's Edit menu acts on: the focused window's journal
/// state — both titles, both enabled flags, and the traversal to run. The
/// same shape `CommitMenuTarget` gives the Commit menu.
public struct JournalMenuTarget {
    public enum Kind: Sendable { case undo, redo }

    public let undoTitle: String
    public let redoTitle: String
    /// #0613: why each step is disabled, nil when it is enabled — the
    /// toolbar buttons' help text. Enabled is exactly "no reason".
    public let undoDisabledReason: String?
    public let redoDisabledReason: String?
    public let perform: (Kind) -> Void
    /// #0623: the toolbar Undo button's list — this worktree's undoable
    /// steps, newest first (`JournalUndoList.rows`) — whether its rows can
    /// be chosen now (false while any operation runs), and the multi-step
    /// undo a row runs.
    public let undoRows: [JournalUndoRow]
    public let undoRowsEnabled: Bool
    public let performUndoSteps: (Int) -> Void
    /// #0650: the same walk with the later changes stashed first — the
    /// preview popover's Stash & Undo.
    public let performStashAndUndoSteps: (Int) -> Void
    /// #0624: reads what undoing from the first step back to the final
    /// step's entry would change — the "Undo X will…" popover's contents.
    public let loadUndoPreview: (_ firstStep: JournalEntryID, _ finalStep: JournalEntryID)
        async throws -> JournalUndoPreview

    public var undoEnabled: Bool { undoDisabledReason == nil }
    public var redoEnabled: Bool { redoDisabledReason == nil }

    public init(
        undoTitle: String, redoTitle: String,
        undoDisabledReason: String?, redoDisabledReason: String?,
        undoRows: [JournalUndoRow] = [], undoRowsEnabled: Bool = false,
        performUndoSteps: @escaping (Int) -> Void = { _ in },
        performStashAndUndoSteps: @escaping (Int) -> Void = { _ in },
        loadUndoPreview: @escaping (JournalEntryID, JournalEntryID) async throws -> JournalUndoPreview
            = { _, _ in throw CancellationError() },
        perform: @escaping (Kind) -> Void
    ) {
        self.undoTitle = undoTitle
        self.redoTitle = redoTitle
        self.undoDisabledReason = undoDisabledReason
        self.redoDisabledReason = redoDisabledReason
        self.undoRows = undoRows
        self.undoRowsEnabled = undoRowsEnabled
        self.performUndoSteps = performUndoSteps
        self.performStashAndUndoSteps = performStashAndUndoSteps
        self.loadUndoPreview = loadUndoPreview
        self.perform = perform
    }
}

/// #0623 (guide §11 decision 50): one row of the toolbar Undo button's
/// list — an entry undo would restore, and how many steps reach it.
public nonisolated struct JournalUndoRow: Sendable, Equatable, Identifiable {
    /// The journal entry the row's last step restores.
    public let id: JournalEntryID
    /// How many undo steps reach it: 1 for the newest row.
    public let steps: Int
    /// The entry's `operation` string, display only (#0034 decision 7).
    public let operation: String
    /// The entry's `label`, else its `command`; nil when it has neither.
    public let subject: String?
    public let timestamp: Date
    /// The agent that ran it, or "you" when no agent was recorded.
    public let actor: String
    /// A push or a remote rename/removal: undo stops here (#0459, #0530).
    public let blocked: Bool

    public init(id: JournalEntryID, steps: Int, operation: String, subject: String?,
                timestamp: Date, actor: String, blocked: Bool) {
        self.id = id
        self.steps = steps
        self.operation = operation
        self.subject = subject
        self.timestamp = timestamp
        self.actor = actor
        self.blocked = blocked
    }
}

/// #0623: the pure pieces of the toolbar Undo button's list.
public nonisolated enum JournalUndoList {
    /// Rows shown at most. The list is for the last few steps; older ones
    /// stay reachable one ⌘Z at a time.
    public static let defaultLimit = 10
    /// The actor shown for an entry no agent wrote.
    public static let you = "you"

    /// This worktree's undoable entries, newest first: exactly the entries
    /// repeated undo restores, in that order — the `.history` items (normal
    /// entries of this worktree below the cursor; at present, all of them),
    /// newest first, so row N is N steps. Stops after the first push or
    /// remote rename/removal, which is shown `blocked`: `JournalUndo`
    /// refuses to walk past it, so nothing older can be reached.
    public static func rows(in listing: JournalList.Listing?, limit: Int = defaultLimit) -> [JournalUndoRow] {
        guard let listing else { return [] }
        var rows: [JournalUndoRow] = []
        for item in listing.items.reversed() where item.position == .history {
            guard rows.count < limit, let metadata = item.metadata else { break }
            let blocked = JournalMenu.undoBlocked(operation: metadata.operation)
            rows.append(JournalUndoRow(
                id: item.entry.id, steps: rows.count + 1, operation: metadata.operation,
                subject: metadata.label ?? metadata.command, timestamp: metadata.timestamp,
                actor: metadata.agent?.name ?? you, blocked: blocked))
            if blocked { break }
        }
        return rows
    }

    /// "just now" under a minute, then "N min", "N h", "N d". A timestamp
    /// in the future (a clock step) reads "just now".
    public static func age(of date: Date, now: Date) -> String {
        let seconds = Int(now.timeIntervalSince(date))
        if seconds < 60 { return "just now" }
        if seconds < 3600 { return "\(seconds / 60) min" }
        if seconds < 86400 { return "\(seconds / 3600) h" }
        return "\(seconds / 86400) d"
    }

    /// The menu item: `Fixup “subject” · 6 min · you`, then what choosing
    /// it does — nothing more for the newest row (it is the Undo button's
    /// own step), " — Undo N steps" for an older one, and " — Undo stops
    /// here" for a push.
    public static func title(of row: JournalUndoRow, now: Date) -> String {
        let name = JournalMenuTitles.name(of: row.operation) ?? row.operation
        let subject = row.subject.map { " “\($0)”" } ?? ""
        let base = "\(name)\(subject) · \(age(of: row.timestamp, now: now)) · \(row.actor)"
        if row.blocked { return base + " — Undo stops here" }
        return row.steps > 1 ? base + " — Undo \(row.steps) steps" : base
    }
}

/// #0613 (guide §11 decision 50): the toolbar's Undo/Redo pair, labelled
/// with the step each would take ("Undo Fixup", "Redo Commit") and disabled
/// with the reason as help text. It reads the same `JournalMenuTarget` the
/// Edit menu does, so the toolbar and ⌘Z / ⇧⌘Z can never disagree; the
/// shortcuts stay on the menu items, not here.
public struct JournalToolbarButtons: View {
    let target: JournalMenuTarget?
    /// #0624: the row whose "Undo X will…" popover is showing.
    @State private var previewing: JournalUndoRow?

    public init(target: JournalMenuTarget?) {
        self.target = target
    }

    public var body: some View {
        Button {
            target?.perform(.undo)
        } label: {
            Label(target?.undoTitle ?? "Undo", systemImage: "arrow.uturn.backward")
        }
        .help(Self.help(title: target?.undoTitle, reason: target?.undoDisabledReason, open: target != nil))
        .disabled(!(target?.undoEnabled ?? false))
        .accessibilityIdentifier("toolbar-undo")

        Button {
            target?.perform(.redo)
        } label: {
            Label(target?.redoTitle ?? "Redo", systemImage: "arrow.uturn.forward")
        }
        .help(Self.help(title: target?.redoTitle, reason: target?.redoDisabledReason, open: target != nil))
        .disabled(!(target?.redoEnabled ?? false))
        .accessibilityIdentifier("toolbar-redo")

        // #0794: the list follows the pair, so Undo and Redo sit together.
        // #0623: the list beside Undo — this worktree's journal, newest
        // first. Choosing an older row undoes back to it in one walk.
        // #0624: choosing a row first shows what that undo will do, in a
        // popover under this button; its Undo button runs the walk.
        let rows = target?.undoRows ?? []
        Menu {
            Section("Recent operations · this worktree") {
                if rows.isEmpty { Text("Nothing to undo") }
                let now = Date()
                ForEach(rows) { row in
                    Button(JournalUndoList.title(of: row, now: now)) {
                        previewing = row
                    }
                    .disabled(row.blocked || !(target?.undoRowsEnabled ?? false))
                }
            }
        } label: {
            Label("Recent Operations", systemImage: "clock.arrow.circlepath")
        }
        .labelStyle(.iconOnly)
        .help(target == nil ? "No repository is open." : "Recent operations in this worktree")
        .disabled(target == nil)
        .accessibilityIdentifier("toolbar-undo-list")
        .popover(item: $previewing, arrowEdge: .bottom) { row in
            UndoPreviewPopover(
                row: row,
                firstStep: rows.first?.id ?? row.id,
                boundary: rows.last { $0.blocked },
                load: { first, final in
                    guard let target else { throw CancellationError() }
                    return try await target.loadUndoPreview(first, final)
                },
                confirm: {
                    previewing = nil
                    target?.performUndoSteps(row.steps)
                },
                stashAndConfirm: {
                    previewing = nil
                    target?.performStashAndUndoSteps(row.steps)
                },
                cancel: { previewing = nil })
        }
    }

    /// The help text: the reason when disabled, the title when enabled.
    public nonisolated static func help(title: String?, reason: String?, open: Bool) -> String {
        guard open else { return "No repository is open." }
        return reason ?? title ?? ""
    }
}

extension FocusedValues {
    @Entry public var journalMenuTarget: JournalMenuTarget? = nil
}

/// Edit ▸ Undo (⌘Z) and Redo (⇧⌘Z), replacing the `.undoRedo` group the
/// system Edit menu fills (#0393). When the key window's first responder is
/// an `NSText` view — #0359's message editor, #0375's split sheet — the
/// items forward `undo:` / `redo:` down the responder chain instead of
/// calling the journal, so text editing keeps its own undo stack, which
/// replacing the command group would otherwise take away.
public struct JournalCommands: Commands {
    @FocusedValue(\.journalMenuTarget) private var target

    public init() {}

    public var body: some Commands {
        let responder = NSApp.keyWindow?.firstResponder
        let editingUndo = JournalMenu.routesToText(responder)
        let editingRedo = JournalMenu.routesToText(responder, redo: true)
        CommandGroup(replacing: .undoRedo) {
            // #0448: forward only while a text view is first responder.
            // Sent unconditionally, `undo:` found a taker in the responder
            // chain with no text view focused, and the journal never ran
            // (measured in the VM, 2026-09-28).
            Button(target?.undoTitle ?? "Undo") {
                if JournalMenu.routesToText(NSApp.keyWindow?.firstResponder),
                   NSApp.sendAction(Selector(("undo:")), to: nil, from: nil) { return }
                target?.perform(.undo)
            }
            .keyboardShortcut("z", modifiers: .command)
            .disabled(!(target?.undoEnabled ?? false) && !editingUndo)

            Button(target?.redoTitle ?? "Redo") {
                if JournalMenu.routesToText(NSApp.keyWindow?.firstResponder),
                   NSApp.sendAction(Selector(("redo:")), to: nil, from: nil) { return }
                target?.perform(.redo)
            }
            .keyboardShortcut("z", modifiers: [.command, .shift])
            .disabled(!(target?.redoEnabled ?? false) && !editingRedo)
        }
    }
}
