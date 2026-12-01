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

    public var undoEnabled: Bool { undoDisabledReason == nil }
    public var redoEnabled: Bool { redoDisabledReason == nil }

    public init(
        undoTitle: String, redoTitle: String,
        undoDisabledReason: String?, redoDisabledReason: String?,
        perform: @escaping (Kind) -> Void
    ) {
        self.undoTitle = undoTitle
        self.redoTitle = redoTitle
        self.undoDisabledReason = undoDisabledReason
        self.redoDisabledReason = redoDisabledReason
        self.perform = perform
    }
}

/// #0613 (guide §11 decision 50): the toolbar's Undo/Redo pair, labelled
/// with the step each would take ("Undo Fixup", "Redo Commit") and disabled
/// with the reason as help text. It reads the same `JournalMenuTarget` the
/// Edit menu does, so the toolbar and ⌘Z / ⇧⌘Z can never disagree; the
/// shortcuts stay on the menu items, not here.
public struct JournalToolbarButtons: View {
    let target: JournalMenuTarget?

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
