// RewriteDiffPlainText.swift — plain text for `switchyard rewrite-diff` (#0742).

/// A header, then one row per pair in `git range-diff`'s own layout:
///
///     Rewrite 01J… (rebase): 1a2b3c4..9f8e7d6 -> 1a2b3c4..5d6e7f8
///     1:  aaaaaaa = 1:  bbbbbbb first
///     2:  ccccccc ! 2:  ddddddd second
///     3:  eeeeeee < -:  ------- dropped
///     -:  ------- > 3:  fffffff added
nonisolated enum RewriteDiffPlainText: PlainTextRenderer {
    static let command = "rewrite-diff"

    static func render(_ context: PlainTextContext) -> String? {
        let result = context.result
        guard let entry = result["entryID"]?.string,
              let rows = result["rows"]?.array
        else { return nil }
        let short = HistoryPlainText.short
        var header = "Rewrite \(entry)"
        if let source = result["rewriteSource"]?.string, !source.isEmpty {
            header += " (\(source))"
        }
        if let ranges = result["ranges"],
           let base = ranges["base"]?.string,
           let oldTip = ranges["oldTip"]?.string,
           let newTip = ranges["newTip"]?.string {
            header += ": \(short(base))..\(short(oldTip)) -> \(short(base))..\(short(newTip))"
        }
        var lines = [header]
        if rows.isEmpty { lines.append("No commits compared") }
        for row in rows {
            let marker = switch row["status"]?.string {
            case "identical": "="
            case "modified": "!"
            case "oldOnly": "<"
            case "newOnly": ">"
            default: "?"
            }
            lines.append("\(side(row["old"])) \(marker) \(side(row["new"])) \(row["subject"]?.string ?? "")")
        }
        return lines.joined(separator: "\n")
    }

    private static func side(_ value: JSONValue?) -> String {
        guard let value, let number = value["number"]?.int, let oid = value["oid"]?.string else {
            return "-:  -------"
        }
        return "\(number):  \(HistoryPlainText.short(oid))"
    }
}
