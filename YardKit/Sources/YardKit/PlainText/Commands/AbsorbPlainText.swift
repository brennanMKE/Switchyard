// AbsorbPlainText.swift — plain text for `switchyard absorb` (#0742).

/// A count line, one line per hunk, then the new head:
///
///     Absorbed 2 hunks, 1 left staged
///       a.txt -> 1a2b3c4
///       b.txt -> 9f8e7d6
///       c.txt stays staged: lines blame to more than one commit
///     HEAD is now 5d6e7f8
///     See the rewrite: switchyard rewrite-diff <entryID>
///
/// `--dry-run` says `Would absorb` and counts the plan; an empty plan says
/// `Nothing to absorb`.
nonisolated enum AbsorbPlainText: PlainTextRenderer {
    static let command = "absorb"

    static func render(_ context: PlainTextContext) -> String? {
        let result = context.result
        guard let hunks = result["hunks"]?.array else { return nil }
        if hunks.isEmpty { return "Nothing to absorb" }

        let dryRun = context.arguments.contains("--dry-run")
        let planned = hunks.filter { $0["leftStaged"]?.bool == false }.count
        let absorbed = dryRun ? planned : (result["absorbed"]?.int ?? planned)
        let left = result["leftStaged"]?.int ?? (hunks.count - planned)
        let noun = absorbed == 1 ? "hunk" : "hunks"
        var lines = ["\(dryRun ? "Would absorb" : "Absorbed") \(absorbed) \(noun), \(left) left staged"]

        for hunk in hunks {
            let path = hunk["path"]?.string ?? "?"
            if let target = hunk["target"]?.string, hunk["leftStaged"]?.bool != true {
                lines.append("  \(path) -> \(HistoryPlainText.short(target))")
            } else if let reason = hunk["reason"]?.string, !reason.isEmpty {
                lines.append("  \(path) stays staged: \(reason)")
            } else {
                lines.append("  \(path) stays staged")
            }
        }
        lines += HistoryPlainText.tail(result, head: result["head"]?.string)
        return lines.joined(separator: "\n")
    }
}
