// WtWherePlainText.swift — plain text for `switchyard wt where` (#0749, parent #0742).

import Foundation

/// Aligned label: value lines; absent fields are omitted.
///
///     worktree:       feature
///     path:           /repo-feature
///     git dir:        /repo/.git/worktrees/feature
///     common dir:     /repo/.git
///     main worktree:  /repo
nonisolated enum WtWherePlainText: PlainTextRenderer {
    static let command = "wt where"

    static func render(_ context: PlainTextContext) -> String? {
        let result = context.result
        guard result["gitDir"]?.string != nil else { return nil }
        let fields = [
            ("worktree", "worktreeName"), ("path", "path"), ("git dir", "gitDir"),
            ("common dir", "commonDir"), ("main worktree", "mainWorktreePath"),
        ]
        let present = fields.compactMap { label, key in
            result[key]?.string.map { (label + ":", $0) }
        }
        let width = (present.map(\.0.count).max() ?? 0) + 2
        return present
            .map { $0.0.padding(toLength: width, withPad: " ", startingAt: 0) + $0.1 }
            .joined(separator: "\n")
    }
}
