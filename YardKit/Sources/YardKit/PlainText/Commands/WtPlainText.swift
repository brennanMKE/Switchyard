// WtPlainText.swift — plain text for `switchyard wt list` (#0748, parent #0742).

import Foundation

/// `git worktree list` style: path, short head, branch, then any flags.
///
///     /repo            a1b2c3d [main]
///     /repo-feature    e4f5a6b [feature] locked
///     /repo-detached   0a1b2c3 (detached HEAD)
///
/// An empty list prints "no worktrees".
nonisolated enum WtPlainText: PlainTextRenderer {
    static let command = "wt"

    static func render(_ context: PlainTextContext) -> String? {
        guard let worktrees = context.result.array else { return nil }
        if worktrees.isEmpty { return "no worktrees" }
        let paths = worktrees.map { $0["path"]?.string ?? "(unknown)" }
        let width = paths.map(\.count).max() ?? 0
        var lines: [String] = []
        for (worktree, path) in zip(worktrees, paths) {
            var parts = [path.padding(toLength: width, withPad: " ", startingAt: 0)]
            if worktree["bare"]?.bool == true {
                parts.append("(bare)")
            } else {
                parts.append(String((worktree["head"]?.string ?? "0000000").prefix(7)))
                if let branch = worktree["branch"]?.string {
                    parts.append("[\(shortBranch(branch))]")
                } else {
                    parts.append("(detached HEAD)")
                }
            }
            if worktree["locked"]?.bool == true { parts.append("locked") }
            if worktree["prunable"]?.bool == true { parts.append("prunable") }
            lines.append(parts.joined(separator: " "))
        }
        return lines.joined(separator: "\n")
    }

    private static func shortBranch(_ ref: String) -> String {
        ref.hasPrefix("refs/heads/") ? String(ref.dropFirst("refs/heads/".count)) : ref
    }
}
