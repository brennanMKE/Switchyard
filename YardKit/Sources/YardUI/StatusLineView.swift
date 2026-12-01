// StatusLineView.swift
//
// #0610 (umbrella #0605, guide §11 decision 50): the one status line under
// the map — branch and upstream on the left, the last journal operation on
// the right — replacing #0358's header strip at the top of the window. The
// working-tree counts the strip carried moved to the Uncommitted Changes
// row (staged, unstaged, untracked) and the sidebar's Stashes list.

import SwiftUI
import YardGit

/// The right-hand message of the status line: what the journal last did,
/// and — #0614's slot — an optional link that acts on it ("Undo"). #0610
/// fills only `text`; #0614 sets `linkTitle` and hands the view its action.
public nonisolated struct StatusLineMessage: Sendable, Equatable {
    public let text: String
    public let linkTitle: String?

    public init(text: String, linkTitle: String? = nil) {
        self.text = text
        self.linkTitle = linkTitle
    }
}

/// The pure pieces of the status line, testable without a view.
public nonisolated enum StatusLine {
    /// "Last: <operation>" for the journal entry Undo would restore — the
    /// operation that last changed the repository — or nil when there is
    /// nothing to undo or the operation has no display name.
    public static func lastOperation(in listing: JournalList.Listing?) -> StatusLineMessage? {
        guard let name = JournalMenuTitles.name(of: JournalMenu.undoOperation(in: listing)) else {
            return nil
        }
        return StatusLineMessage(text: "Last: \(name)")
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

    /// The trailing message — #0610's last operation, #0614's "what
    /// happened · Undo". Hidden when nil.
    var message: StatusLineMessage?

    /// Runs when the message's link is clicked. #0614 supplies it.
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
        StatusLineView(whereAmI: whereAmI, message: StatusLineMessage(text: "Last: Fixup"))
            .environment(\.colorScheme, .light)
        StatusLineView(whereAmI: whereAmI, message: StatusLineMessage(text: "Last: Fixup"))
            .environment(\.colorScheme, .dark)
    }
    .frame(width: 520)
}
