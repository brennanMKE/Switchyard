// ConflictsPlainText.swift — plain text for `switchyard conflicts` (#0747, parent #0742).

import Foundation

/// `git status` "Unmerged paths" style: how the sides collided, then the path;
/// a path whose recorded rerere resolution was replayed says so.
///
///     both modified:   src/a.swift
///     deleted by them: README.md  (rerere replayed)
///
/// No conflicted paths prints "no conflicts".
nonisolated enum ConflictsPlainText: PlainTextRenderer {
    static let command = "conflicts"

    static func render(_ context: PlainTextContext) -> String? {
        guard let files = context.result["files"]?.array else { return nil }
        if files.isEmpty { return "no conflicts" }
        let replayed = Set(context.result["rerereReplayed"]?.array?.compactMap(\.string) ?? [])
        var lines: [String] = []
        for file in files {
            guard let path = file["path"]?.string else { return nil }
            let kind = describe(file["kind"]?.string ?? "")
            var line = (kind + ":").padding(toLength: 17, withPad: " ", startingAt: 0) + path
            if replayed.contains(path) { line += "  (rerere replayed)" }
            lines.append(line)
        }
        return lines.joined(separator: "\n")
    }

    /// The porcelain XY pair in `git status` words.
    private static func describe(_ kind: String) -> String {
        switch kind {
        case "UU": "both modified"
        case "AA": "both added"
        case "DD": "both deleted"
        case "AU": "added by us"
        case "UA": "added by them"
        case "DU": "deleted by us"
        case "UD": "deleted by them"
        default: kind.isEmpty ? "conflicted" : kind
        }
    }
}
