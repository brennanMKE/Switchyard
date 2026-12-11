// CommitPlainText.swift — plain text for `switchyard commit` (#0774).

/// git's own summary line, from the payload's oid and the `--message` the
/// command ran with (the payload carries no subject):
///
///     [1a2b3c4] Subject
///     [1a2b3c4] Subject (amended HEAD)
///     journal entry: <id>          (with --amend, for rewrite-diff)
nonisolated enum CommitPlainText: PlainTextRenderer {
    static let command = "commit"

    static func render(_ context: PlainTextContext) -> String? {
        let result = context.result
        guard let oid = result["oid"]?.string else { return nil }
        let amended = result["amended"]?.bool ?? false
        var line = "[\(oid.prefix(7))]"
        if let subject = subject(context.arguments) {
            line += " \(subject)"
        }
        if amended { line += " (amended HEAD)" }
        var lines = [line]
        if let entry = result["entryID"]?.scalarText, !entry.isEmpty {
            lines.append("journal entry: \(entry)")
        }
        return lines.joined(separator: "\n")
    }

    /// The first line of the `--message` value, when there is one.
    private static func subject(_ arguments: [String]) -> String? {
        guard let flag = arguments.firstIndex(of: "--message"),
              flag + 1 < arguments.count
        else { return nil }
        let first = arguments[flag + 1].split(separator: "\n", omittingEmptySubsequences: false).first
        guard let first, !first.isEmpty else { return nil }
        return String(first)
    }
}
