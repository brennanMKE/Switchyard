// StatusLineView.swift
//
// #0610 (umbrella #0605, guide §11 decision 50): the one status line under
// the map — branch and upstream on the left, the last journal operation on
// the right — replacing #0358's header strip at the top of the window. The
// working-tree counts the strip carried moved to the Uncommitted Changes
// row (staged, unstaged, untracked) and the sidebar's Stashes list.

import SwiftUI
import YardGit

/// #0614: what the status line's link does — the journal step it takes.
public nonisolated enum StatusLineLink: Sendable, Equatable {
    case undo, redo

    /// The link's title. Redo names its shortcut: after an Undo the user's
    /// next move is as likely to be the keyboard as the link.
    public var title: String {
        switch self {
        case .undo: "Undo"
        case .redo: "Redo ⇧⌘Z"
        }
    }
}

/// The right-hand message of the status line: what the journal last did,
/// and — #0614 — the link that acts on it ("Undo", or "Redo ⇧⌘Z" after an
/// undo).
public nonisolated struct StatusLineMessage: Sendable, Equatable {
    public let text: String
    public let link: StatusLineLink?

    public var linkTitle: String? { link?.title }

    public init(text: String, link: StatusLineLink? = nil) {
        self.text = text
        self.link = link
    }
}

/// #0614: the message the window wrote after its own action, pinned to the
/// journal state that action left. It shows only while the listing still
/// reads that state, so a later Stage, a CLI undo or any other write —
/// which moves the chain — can never leave "Fixed up …" over an Undo that
/// would now undo something else.
public nonisolated struct StatusLineNote: Sendable, Equatable {
    public let message: StatusLineMessage
    public let state: JournalChain.State

    public init(message: StatusLineMessage, state: JournalChain.State) {
        self.message = message
        self.state = state
    }
}

/// The pure pieces of the status line, testable without a view.
public nonisolated enum StatusLine {
    /// "Last: <operation>" for the journal entry Undo would restore — the
    /// operation that last changed the repository — or nil when there is
    /// nothing to undo or the operation has no display name. #0614: it
    /// links Undo unless the step can never be undone (a push, #0459; a
    /// remote rename or removal, #0530).
    public static func lastOperation(in listing: JournalList.Listing?) -> StatusLineMessage? {
        let operation = JournalMenu.undoOperation(in: listing)
        guard let name = JournalMenuTitles.name(of: operation) else { return nil }
        return StatusLineMessage(
            text: "Last: \(name)",
            link: JournalMenu.undoBlocked(operation: operation) ? nil : .undo)
    }

    /// #0614: the line's message — the window's own note while the journal
    /// still reads the state it was written against, else `lastOperation`.
    public static func message(
        note: StatusLineNote?, listing: JournalList.Listing?
    ) -> StatusLineMessage? {
        if let note, let listing, note.state == listing.state { return note.message }
        return lastOperation(in: listing)
    }

    /// #0614: "Undid Fixup", linking Redo — after an Undo of `operation`.
    /// #0650: after Stash & Undo, `keptInStash` adds where the later
    /// changes went.
    public static func undid(operation: String?, keptInStash: Bool = false) -> StatusLineMessage {
        let undid = JournalMenuTitles.name(of: operation).map { "Undid \($0)" } ?? "Undid the last step"
        return StatusLineMessage(
            text: keptInStash ? undid + " · your later changes are in a stash" : undid,
            link: .redo)
    }

    /// #0614: "Redid Fixup", linking Undo — after a Redo of `operation`.
    public static func redid(operation: String?) -> StatusLineMessage {
        StatusLineMessage(
            text: JournalMenuTitles.name(of: operation).map { "Redid \($0)" } ?? "Redid the last step",
            link: .undo)
    }

    /// #0614: what a commit action did, in the words of the commits it
    /// acted on — resolved from `history` *before* the action runs, since a
    /// rewrite replaces their oids. `head` is `WhereAmI.rawHead` (Squash
    /// acts on it). A commit outside the loaded history is named by its
    /// short oid.
    public static func done(
        _ request: CommitActionRequest, head: String, history: [CommitLogEntry]
    ) -> String {
        func entry(_ oid: String) -> CommitLogEntry? { history.first { $0.oid == oid } }
        func subject(_ oid: String) -> String { "“\(entry(oid)?.subject ?? String(oid.prefix(7)))”" }
        func parentSubject(_ oid: String) -> String {
            entry(oid)?.parents.first.map(subject) ?? "its parent"
        }
        switch request {
        case .editMessage(let commit, _): return "Edited the message of \(subject(commit))"
        case .fixupIntoParent(let commit): return "Fixed up \(subject(commit)) into \(parentSubject(commit))"
        case .squashIntoParent: return "Squashed \(subject(head)) into \(parentSubject(head))"
        case .split(let commit, _, _, _): return "Split \(subject(commit))"
        case .swapWithParent(let commit, let parent): return "Moved \(subject(commit)) below \(subject(parent))"
        case .swapWithChild(let commit, let child): return "Moved \(subject(commit)) above \(subject(child))"
        case .delete(let commit): return "Deleted \(subject(commit))"
        case .revert(let commit): return "Reverted \(subject(commit))"
        case .cherryPick(let commit): return "Cherry-picked \(subject(commit))"
        case .merge(let branch): return "Merged “\(branch)”"
        case .rebaseOnto(let base): return "Rebased onto \(subject(base))"
        case .setBranchTip(let commit): return "Moved the branch tip to \(subject(commit))"
        case .addTag(_, let name, _, _): return "Added tag “\(name)”"
        case .createBranch(let name, _): return "Created branch “\(name)”"
        case .renameBranch(let old, let new): return "Renamed “\(old)” to “\(new)”"
        }
    }
}

/// The status line: `TrackingSummary.text(for:)` with the short OID beside
/// it, the last journal operation at the trailing edge, and — only while a
/// git operation is in flight — #0369's warning with #0394's way forward
/// beneath it.
///
/// #0394: Resolve Conflicts… appears while the index holds unmerged entries
/// and opens the app-side resolve pane; Continue appears only for the
/// operation git completes itself (`ConflictHandoff.continuableKind` —
/// never the `Rewrite` family's detached replay); Abort appears for any
/// in-flight operation, behind a confirmation dialog — the `pendingDelete`
/// rule: no `.keyboardShortcut(.defaultAction)` on the destructive button,
/// which must never sit one accidental Return away from undoing an
/// operation. The closures default to nil, so previews and any caller with
/// nothing to hand over keep the warning without actions that do anything.
struct StatusLineView: View {
    let whereAmI: WhereAmI

    /// The trailing message — "what happened · Undo" (#0614), or the last
    /// operation the journal names (#0610). Hidden when nil.
    var message: StatusLineMessage?

    /// Runs when the message's link is clicked — the step `message.link`
    /// names (#0614).
    var onMessageLink: (() -> Void)?

    /// Opens the app-side resolve pane for this repository's conflicts.
    /// Rendered iff `whereAmI.hasConflicts`.
    var onResolveConflicts: (() -> Void)?

    /// Continues the in-flight operation git can complete itself. Rendered
    /// iff `ConflictHandoff.continuableKind(for:)` names one.
    var onContinue: (() -> Void)?

    /// Aborts the in-flight operation — one journal undo plus the
    /// operation's own `--abort`. Rendered iff
    /// `ConflictHandoff.inProgressKind(for:)` names one.
    var onAbort: (() -> Void)?

    /// The pending Abort confirmation. The dialog is the destructive
    /// action's only path to the engine; Cancel and the dismissed return
    /// both leave it unrun.
    @State private var confirmingAbort = false

    /// The operation the line is acting on — the same precedence
    /// `TrackingSummary.operationInProgress` reads, so the warning and the
    /// buttons name the same operation.
    private var operation: ConflictHandoff.Kind? {
        ConflictHandoff.inProgressKind(for: whereAmI)
    }

    /// The lowercase operation name, in the dialog's title and message.
    private var operationName: String? {
        operation.map { ConflictHandoff.name(of: $0) }
    }

    /// The capitalized operation name, on the dialog's destructive button.
    private var operationCapitalized: String? {
        operationName.map { $0.prefix(1).uppercased() + $0.dropFirst() }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(TrackingSummary.text(for: whereAmI))
                    .lineLimit(1)
                    .truncationMode(.middle)
                // #0574: detached, the tracking line already ends with it.
                if let oid = TrackingSummary.separateOID(for: whereAmI) {
                    Text(oid)
                        .font(.system(.callout, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                if let message {
                    Text(message.text)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .accessibilityIdentifier("status-line-message")
                    if let linkTitle = message.linkTitle {
                        Button(linkTitle) { onMessageLink?() }
                            .buttonStyle(.link)
                            .accessibilityIdentifier("status-line-link")
                    }
                }
            }
            if let warning = TrackingSummary.operationInProgress(for: whereAmI) {
                HStack(spacing: 12) {
                    Label(warning, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    actions
                }
            }
        }
        .font(.callout)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("status-line")
        .confirmationDialog(
            "Abort \(operationName ?? "operation")?",
            isPresented: $confirmingAbort,
            titleVisibility: .visible
        ) {
            Button("Abort \(operationCapitalized ?? "Operation")", role: .destructive) {
                confirmingAbort = false
                onAbort?()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "The repository returns to where it was before \(operationName ?? "it started")."
            )
        }
    }

    /// The gated actions beside #0369's warning line. Resolve only while
    /// the index holds unmerged entries; Continue only where git finishes
    /// the operation itself; Abort for any in-flight operation.
    private var actions: some View {
        HStack(spacing: 10) {
            if whereAmI.hasConflicts {
                Button("Resolve Conflicts…") { onResolveConflicts?() }
            }
            if let continuable = ConflictHandoff.continuableKind(for: whereAmI) {
                Button("Continue (\(ConflictHandoff.name(of: continuable)))") {
                    onContinue?()
                }
            }
            if operation != nil {
                Button("Abort") { confirmingAbort = true }
            }
        }
        .controlSize(.small)
    }
}

#Preview("Light and Dark") {
    let whereAmI = WhereAmI(
        branch: "main",
        upstream: "origin/main",
        ahead: 1,
        behind: 0,
        isMidRebase: false,
        isMidMerge: false,
        isMidCherryPick: false,
        isMidRevert: false,
        stashCount: 0,
        untrackedCount: 2,
        unstagedCount: 1,
        stagedCount: 0,
        hasConflicts: false,
        conflictCount: 0,
        headOID: "a1b2c3d",
        rawHead: "a1b2c3d0000000000000000000000000000000"
    )
    VStack(spacing: 0) {
        StatusLineView(whereAmI: whereAmI, message: StatusLineMessage(
            text: "Fixed up “Record round cost” into “Banner keeps its Reminder”", link: .undo))
            .environment(\.colorScheme, .light)
        StatusLineView(whereAmI: whereAmI, message: StatusLine.undid(operation: "fixup"))
            .environment(\.colorScheme, .dark)
    }
    .frame(width: 520)
}
