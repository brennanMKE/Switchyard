// FileHistoryPlainText.swift — plain text for `switchyard file-history` (#0783, parent #0742).

import Foundation

/// `git log --follow --oneline --name-status` folded onto one line per
/// commit: short sha, date (UTC), what the commit did to the file, the
/// author, the subject, and the earlier name across a rename.
///
///     a1b2c3d 2024-01-02 M Ada Lovelace  Tidy the parser
///     e4f5a6b 2023-12-30 R Grace Hopper  Rename the parser  (from Old.swift)
///
/// A path no commit touched prints "no commits changed <path>".
nonisolated enum FileHistoryPlainText: PlainTextRenderer {
    static let command = "file-history"

    static func render(_ context: PlainTextContext) -> String? {
        guard let commits = context.result["commits"]?.array else { return nil }
        if commits.isEmpty {
            return "no commits changed \(context.result["path"]?.string ?? "this path")"
        }
        let authorWidth = commits.map { ($0["author"]?.string ?? "").count }.max() ?? 0
        var lines: [String] = []
        for commit in commits {
            guard let oid = commit["oid"]?.string else { return nil }
            let date = BlamePlainText.day(commit["authorTime"]?.int ?? 0, zone: "+0000")
            let status = commit["status"]?.string ?? "?"
            let author = (commit["author"]?.string ?? "")
                .padding(toLength: authorWidth, withPad: " ", startingAt: 0)
            var line = "\(oid.prefix(7)) \(date) \(status) \(author)  \(commit["subject"]?.string ?? "")"
            if let previous = commit["previousPath"]?.string {
                line += "  (from \(previous))"
            }
            lines.append(line)
        }
        return lines.joined(separator: "\n")
    }
}
