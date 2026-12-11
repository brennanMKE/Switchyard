// StatusPlainText.swift — plain text for `switchyard status` (#0746, parent #0742).

import Foundation

/// `git status -s` style: a two-column XY code (index, worktree) and the path.
///
///     M  staged.txt
///      M edited.txt
///     R  new.txt -> old.txt
///     ?? notes.md
///
/// An empty `entries` list prints "nothing to commit, working tree clean".
nonisolated enum StatusPlainText: PlainTextRenderer {
    static let command = "status"

    static func render(_ context: PlainTextContext) -> String? {
        guard let entries = context.result["entries"]?.array else { return nil }
        if entries.isEmpty { return "nothing to commit, working tree clean" }
        var lines: [String] = []
        for entry in entries {
            guard let path = entry["path"]?.string else { return nil }
            let staged = entry["staged"]?.string ?? "."
            let worktree = entry["worktree"]?.string ?? "."
            let code: String
            if staged == "?" || worktree == "?" {
                code = "??"
            } else if staged == "!" || worktree == "!" {
                code = "!!"
            } else {
                code = column(staged) + column(worktree)
            }
            var line = "\(code) \(path)"
            if let original = entry["originalPath"]?.string {
                line += " -> \(original)"
            }
            lines.append(line)
        }
        return lines.joined(separator: "\n")
    }

    /// One porcelain state character as `git status -s` prints it.
    private static func column(_ state: String) -> String {
        switch state {
        case ".": " "
        case "u": "U"
        default: state
        }
    }
}
