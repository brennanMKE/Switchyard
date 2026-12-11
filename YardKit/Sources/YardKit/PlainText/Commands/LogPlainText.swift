// LogPlainText.swift — plain text for `switchyard log` (#0751, parent #0742).

import Foundation

/// `git log --oneline --decorate` style: short sha, refs in parentheses, subject.
///
///     a1b2c3d (HEAD -> main, origin/main) Add the toolbar
///     e4f5a6b Fix the sidebar
///
/// An empty log prints "no commits".
nonisolated enum LogPlainText: PlainTextRenderer {
    static let command = "log"

    static func render(_ context: PlainTextContext) -> String? {
        guard let commits = context.result.array else { return nil }
        if commits.isEmpty { return "no commits" }
        var lines: [String] = []
        for commit in commits {
            guard let oid = commit["oid"]?.string else { return nil }
            var line = String(oid.prefix(7))
            if let refs = commit["refs"]?.string, !refs.isEmpty {
                line += " (\(refs))"
            }
            let subject = subject(of: commit["message"]?.string ?? "")
            if !subject.isEmpty { line += " \(subject)" }
            lines.append(line)
        }
        return lines.joined(separator: "\n")
    }

    /// The first non-empty line of a commit message, trimmed.
    private static func subject(of message: String) -> String {
        message.split(separator: "\n", omittingEmptySubsequences: true)
            .lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? ""
    }
}
