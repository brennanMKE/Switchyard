// JournalRefusal.swift
//
// #0625 (umbrella #0621, guide §11 decision 50): an undo or redo the engine
// refused, in plain words. Two refusals have their own wording and a button
// that goes to what the refusal is about — another tool moved a ref since
// the step (`CrossToolGuard.Error.repositoryChanged`: Show in Map, which
// selects that ref's tip), and the files changed after the last operation
// that the step would overwrite (#0622's `laterChangesWouldBeOverwritten`:
// Show Changes). Anything else keeps the engine's own message. Pure, so
// JournalRefusalTests reaches every sentence without scene machinery.

import Foundation
import YardGit

/// The alert a refused undo or redo shows: a title, the message, and at
/// most one button besides OK.
public nonisolated struct JournalRefusal: Equatable, Sendable {
    /// The alert's extra button.
    public enum Action: Equatable, Sendable {
        /// "Show in Map": select this ref's tip in the map. The full ref
        /// name (`refs/heads/main`), or `HEAD` when `HEAD` itself is
        /// detached.
        case showInMap(ref: String)
        /// "Show Changes": the Changes view, where the later edits are.
        case showChanges

        public var title: String {
            switch self {
            case .showInMap: "Show in Map"
            case .showChanges: "Show Changes"
            }
        }
    }

    public let title: String
    public let message: String
    public let action: Action?
    /// #0650: an undo refused for later changes also offers **Stash &
    /// Undo** — the same walk, `steps` long, with those changes stashed
    /// first. Nil for every other refusal, and for a redo.
    public let stashAndUndoSteps: Int?

    public init(title: String, message: String, action: Action?, stashAndUndoSteps: Int? = nil) {
        self.title = title
        self.message = message
        self.action = action
        self.stashAndUndoSteps = stashAndUndoSteps
    }

    /// #0650: the Stash & Undo button's title.
    public static let stashAndUndoTitle = "Stash & Undo"

    /// #0650: the message of the stash Stash & Undo makes — "Changes made
    /// after Fixup" — so the stash list says where the edits came from.
    public static func stashMessage(operation: String?) -> String {
        "Changes made after " + (JournalMenuTitles.name(of: operation) ?? "the last operation")
    }

    /// Paths named in the message at most; the rest are counted.
    public static let pathLimit = 5

    /// The alert for `error`, thrown by an undo of `steps` steps (or a
    /// redo, when `redo`) whose newest step is `operation` — the entry's
    /// operation string, nil when unknown.
    public static func make(for error: any Error, redo: Bool, steps: Int = 1,
                            operation: String?) -> JournalRefusal {
        let name = JournalMenuTitles.name(of: operation)
        let title = redo
            ? "Couldn’t Redo" + (name.map { " \($0)" } ?? "")
            : steps > 1 ? "Couldn’t Undo \(steps) Steps"
            : "Couldn’t Undo" + (name.map { " \($0)" } ?? "")
        if let error = error as? CrossToolGuard.Error,
           case let .repositoryChanged(divergences) = error, !divergences.isEmpty {
            let lines = divergences.map(line(for:)).joined(separator: "\n")
            return JournalRefusal(
                title: title,
                message: lines + "\n\n" + (redo ? "Redo" : "Undo")
                    + " would overwrite that, so nothing was changed.",
                action: divergences.lazy.compactMap(mapTarget(of:)).first.map { .showInMap(ref: $0) })
        }
        if let error = error as? JournalRestore.Error,
           case let .laterChangesWouldBeOverwritten(paths) = error {
            let since = redo ? "the undo" : name ?? "the last operation"
            return JournalRefusal(
                title: title,
                message: "These files changed after \(since), and "
                    + (redo ? "redoing" : "undoing") + " would overwrite them: "
                    + list(paths) + ".\n\nNothing was changed.",
                action: .showChanges,
                stashAndUndoSteps: redo ? nil : steps)
        }
        return JournalRefusal(title: title, message: String(describing: error), action: nil)
    }

    /// One moved ref: "main was changed outside Switchyard since this step
    /// (expected bd9e754, now 3f0c1aa)". A ref that appeared reads
    /// "created … (now …)", one that went away "deleted … (expected …)";
    /// `HEAD` is "The checked-out branch" and its values are branch names
    /// when symbolic.
    public static func line(for divergence: CrossToolGuard.Divergence) -> String {
        let subject = divergence.ref == "HEAD"
            ? "The checked-out branch" : JournalUndoPreview.shortName(divergence.ref)
        let tail = " outside Switchyard since this step"
        switch (divergence.expected, divergence.actual) {
        case let (nil, actual?):
            return "\(subject) was created\(tail) (now \(value(actual)))"
        case let (expected?, nil):
            return "\(subject) was deleted\(tail) (expected \(value(expected)))"
        default:
            return "\(subject) was changed\(tail) (expected \(value(divergence.expected))"
                + ", now \(value(divergence.actual)))"
        }
    }

    /// A ref value as the message shows it: an oid's first seven
    /// characters, a symbolic `HEAD` (`ref:refs/heads/main`) as its
    /// branch's short name, an absent side as "none".
    public static func value(_ raw: String?) -> String {
        guard let raw else { return "none" }
        if raw.hasPrefix("ref:") {
            return JournalUndoPreview.shortName(String(raw.dropFirst("ref:".count)))
        }
        return String(raw.prefix(7))
    }

    /// The ref Show in Map selects for one divergence — the ref as it is
    /// now — or nil when nothing is left to show (deleted). `HEAD`
    /// resolves to the branch it now names, or stays `HEAD` when detached.
    public static func mapTarget(of divergence: CrossToolGuard.Divergence) -> String? {
        guard let actual = divergence.actual else { return nil }
        guard divergence.ref == "HEAD" else { return divergence.ref }
        return actual.hasPrefix("ref:") ? String(actual.dropFirst("ref:".count)) : "HEAD"
    }

    /// "a.txt, b.txt" — the first `pathLimit`, then "and N more".
    public static func list(_ paths: [String]) -> String {
        let shown = paths.prefix(pathLimit).joined(separator: ", ")
        return paths.count > pathLimit ? shown + " and \(paths.count - pathLimit) more" : shown
    }
}
