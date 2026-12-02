// UndoPreviewPopover.swift
//
// #0624 (umbrella #0621, guide §11 decision 50): "Undo X will…". Choosing a
// row in the toolbar's undo list (#0623) opens this popover under the list
// button instead of undoing at once: which branches and tags move (old →
// new short ids), the commits that return and leave, whether the staged and
// unstaged files change, the files #0622 would refuse to overwrite, and that
// the remotes are not affected (or where Undo stops, at a push). Its
// default button runs the walk. The text is a pure function of a
// `JournalUndoPreview`, so it is unit-tested without a window.

import SwiftUI
import YardGit

/// One line of the preview.
public nonisolated struct UndoPreviewLine: Sendable, Equatable {
    public enum Style: Sendable, Equatable {
        /// A statement about what changes.
        case plain
        /// Detail under a statement — a commit in a list.
        case detail
        /// The undo will be refused (#0622).
        case warning
    }

    public let text: String
    public let style: Style

    public init(_ text: String, _ style: Style = .plain) {
        self.text = text
        self.style = style
    }
}

/// The preview's words, in user terms: "Move main back a77f310 → bd9e754",
/// never "restore refs".
public nonisolated enum UndoPreviewText {
    /// Commits listed under each heading; the rest are counted.
    public static let commitsShown = 5
    /// Paths named in a staged/unstaged line; the rest are counted.
    public static let pathsShown = 3

    /// "Undo Fixup" for the newest row, "Undo 2 Steps" for an older one —
    /// the confirm button's title.
    public static func action(for row: JournalUndoRow) -> String {
        if row.steps > 1 { return "Undo \(row.steps) Steps" }
        return "Undo " + (JournalMenuTitles.name(of: row.operation) ?? row.operation)
    }

    /// "Undo Fixup will…".
    public static func heading(for row: JournalUndoRow) -> String {
        action(for: row) + " will…"
    }

    public static func short(_ oid: String) -> String {
        String(oid.prefix(7))
    }

    /// `main`, `tag v1.0`, `origin/main`.
    public static func name(of ref: String) -> String {
        let short = JournalUndoPreview.shortName(ref)
        return ref.hasPrefix("refs/tags/") ? "tag " + short : short
    }

    /// "Move main back a77f310 → bd9e754".
    public static func line(for move: JournalUndoPreview.RefMove) -> String {
        let name = name(of: move.ref)
        let to = short(move.to)
        guard let from = move.from.map(short) else { return "Bring back \(name) at \(to)" }
        switch move.direction {
        case .back: return "Move \(name) back \(from) → \(to)"
        case .forward: return "Move \(name) forward \(from) → \(to)"
        case .moved, .recreated: return "Move \(name) \(from) → \(to)"
        }
    }

    /// "Switch to feature" or "Check out bd9e754 (detached)".
    public static func line(for head: RefSnapshot.Head) -> String {
        switch head {
        case let .symbolic(target): "Switch to \(name(of: target))"
        case let .detached(oid): "Check out \(short(oid)) (detached)"
        }
    }

    /// "none", "a.txt, b.txt", "a.txt, b.txt, c.txt +2 more".
    public static func list(_ paths: [String]) -> String {
        guard !paths.isEmpty else { return "none" }
        let named = paths.prefix(pathsShown).joined(separator: ", ")
        return paths.count > pathsShown ? "\(named) +\(paths.count - pathsShown) more" : named
    }

    /// "Staged: unchanged" or "Staged: none → one.txt".
    public static func change(_ label: String, now: [String], after: [String]?) -> String {
        guard let after else { return "\(label): put back as recorded (a conflicted index)" }
        if after == now { return "\(label): unchanged" }
        return "\(label): \(list(now)) → \(list(after))"
    }

    /// Every line, in order: the refusal first, then refs, HEAD, commits,
    /// what is left alone, the files, and the remotes. `boundary` is the
    /// list's blocked row (a push or remote change) when it has one.
    public static func lines(of preview: JournalUndoPreview, boundary: JournalUndoRow?,
                             now: Date) -> [UndoPreviewLine] {
        var lines: [UndoPreviewLine] = []
        if !preview.laterChanges.isEmpty {
            // #0650: the popover's Stash & Undo button is the remedy, so
            // the line no longer tells the user to stash by hand.
            lines.append(UndoPreviewLine(
                "Undo would overwrite changes made after the last operation: "
                    + preview.laterChanges.joined(separator: ", ")
                    + ". Stash & Undo keeps them in a stash.",
                .warning))
        }
        lines += preview.refMoves.map { UndoPreviewLine(line(for: $0)) }
        if let head = preview.head { lines.append(UndoPreviewLine(line(for: head))) }
        if preview.refMoves.isEmpty, preview.head == nil {
            lines.append(UndoPreviewLine("Branches and tags: unchanged"))
        }
        lines += commits("Commits that return", preview.returning)
        lines += commits("Commits that leave the branches (Redo brings them back)", preview.leaving)
        if !preview.unrecorded.isEmpty {
            lines.append(UndoPreviewLine(
                "Left as they are: " + preview.unrecorded.joined(separator: ", ") + " (created later)"))
        }
        lines.append(UndoPreviewLine(change("Staged", now: preview.stagedNow, after: preview.stagedAfter)))
        lines.append(UndoPreviewLine(change("Unstaged", now: preview.unstagedNow, after: preview.unstagedAfter)))
        if let boundary {
            let name = JournalMenuTitles.name(of: boundary.operation) ?? boundary.operation
            lines.append(UndoPreviewLine(
                "Undo stops at \(name) · \(JournalUndoList.age(of: boundary.timestamp, now: now)): "
                    + "the remote keeps what it has"))
        }
        lines.append(UndoPreviewLine(preview.remotes.isEmpty
            ? "No remotes"
            : preview.remotes.joined(separator: ", ") + ": not affected"))
        return lines
    }

    static func commits(_ heading: String, _ commits: [JournalUndoPreview.Commit]) -> [UndoPreviewLine] {
        guard !commits.isEmpty else { return [] }
        var lines = [UndoPreviewLine("\(heading): \(commits.count)")]
        lines += commits.prefix(commitsShown).map { UndoPreviewLine("\(short($0.oid)) \($0.subject)", .detail) }
        if commits.count > commitsShown {
            lines.append(UndoPreviewLine("and \(commits.count - commitsShown) more", .detail))
        }
        return lines
    }
}

/// The popover itself: the heading, the lines once loaded, and Cancel /
/// Undo. Undo is disabled while loading and when #0622 would refuse.
struct UndoPreviewPopover: View {
    let row: JournalUndoRow
    let firstStep: JournalEntryID
    let boundary: JournalUndoRow?
    let load: (JournalEntryID, JournalEntryID) async throws -> JournalUndoPreview
    let confirm: () -> Void
    /// #0650: undo with the later changes stashed first.
    let stashAndConfirm: () -> Void
    let cancel: () -> Void

    @State private var preview: JournalUndoPreview?
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(UndoPreviewText.heading(for: row))
                .font(.headline)
                .accessibilityIdentifier("undo-preview-heading")
            if let preview {
                let lines = UndoPreviewText.lines(of: preview, boundary: boundary, now: Date())
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(line.text)
                        .font(line.style == .detail ? .callout.monospaced() : .callout)
                        .foregroundStyle(style(line.style))
                        .padding(.leading, line.style == .detail ? 12 : 0)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier(line.style == .warning ? "undo-preview-warning" : "undo-preview-line")
                }
            } else if let failure {
                Text("Couldn’t read what Undo will change: \(failure)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ProgressView().controlSize(.small)
            }
            HStack {
                Spacer()
                Button("Cancel", action: cancel)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("undo-preview-cancel")
                // #0650: later changes would be overwritten — Stash & Undo
                // takes the Undo button's place.
                if let preview, !preview.laterChanges.isEmpty {
                    Button(JournalRefusal.stashAndUndoTitle, action: stashAndConfirm)
                        .keyboardShortcut(.defaultAction)
                        .accessibilityIdentifier("undo-preview-stash-and-undo")
                } else {
                    Button(UndoPreviewText.action(for: row), action: confirm)
                        .keyboardShortcut(.defaultAction)
                        .disabled(!canConfirm)
                        .accessibilityIdentifier("undo-preview-confirm")
                }
            }
            .padding(.top, 4)
        }
        .padding(12)
        .frame(width: 400, alignment: .leading)
        .task {
            do {
                preview = try await load(firstStep, row.id)
            } catch {
                failure = String(describing: error)
            }
        }
    }

    /// Loaded and not refused; a preview that failed to load still lets
    /// the undo run — the engine checks everything again.
    private var canConfirm: Bool {
        if let preview { return preview.laterChanges.isEmpty }
        return failure != nil
    }

    /// Semantic colours only, so Light and Dark both read (decision 50):
    /// the system orange adapts per appearance.
    private func style(_ style: UndoPreviewLine.Style) -> AnyShapeStyle {
        switch style {
        case .plain: AnyShapeStyle(.primary)
        case .detail: AnyShapeStyle(.secondary)
        case .warning: AnyShapeStyle(.orange)
        }
    }
}
