// JournalLabel.swift

import Foundation

/// The short subject a journaled operation records as its entry's
/// `JournalEntryMetadata.label` (#0645) — what the toolbar's undo list
/// (#0623) shows in quotes after the operation name.
///
/// **A label is display text and never fails an operation.** Every lookup
/// here returns `nil` rather than throwing: an operation that would succeed
/// must not be refused because its subject could not be read.
enum JournalLabel {

    /// The first non-blank line of `message`, trimmed — the subject git
    /// itself would show for a commit with that message. `nil` when the
    /// message has no non-blank line.
    static func subject(ofMessage message: String) -> String? {
        message.split(whereSeparator: \.isNewline)
            .lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty }
    }

    /// The subject (`%s`) of the commit `revision` names, read before the
    /// operation changes anything. `nil` when the revision does not resolve
    /// or the subject is empty.
    static func subject(
        ofCommit revision: String,
        at path: String,
        git: GitProcess,
        extraEnvironment: [String: String] = [:]
    ) -> String? {
        guard let output = try? git.run(
            ["log", "-n", "1", "--format=%s", revision, "--"],
            workingDirectory: path,
            extraEnvironment: extraEnvironment)
        else { return nil }
        return subject(ofMessage: output.text)
    }

    /// A list of repository-relative paths (#0647): the first, plus
    /// " +N more" when there are others. `nil` for an empty list.
    static func paths(_ paths: [String]) -> String? {
        guard let first = paths.first else { return nil }
        return paths.count == 1 ? first : "\(first) +\(paths.count - 1) more"
    }

    /// A count of hunks or lines (#0647): "1 hunk", "3 hunks". `noun` is
    /// the singular; the plural adds "s".
    static func count(_ count: Int, _ noun: String) -> String {
        "\(count) \(noun)\(count == 1 ? "" : "s")"
    }

    /// A remote branch as `git status` names it (#0647): `origin/main` for
    /// remote `origin` and ref `refs/heads/main`. A ref outside
    /// `refs/heads/` is kept whole.
    static func remoteBranch(_ remote: String, ref: String) -> String {
        let heads = "refs/heads/"
        let branch = ref.hasPrefix(heads) ? String(ref.dropFirst(heads.count)) : ref
        return "\(remote)/\(branch)"
    }

    /// Fetch's label when it fetches every remote (`git fetch --all`).
    static let allRemotes = "all remotes"
}
