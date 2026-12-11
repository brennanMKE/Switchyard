// SplitPlainText.swift — plain text for `switchyard split` (#0742).

///     Split 1a2b3c4 into 2 commits: 5d6e7f8, 9a8b7c6
///     See the rewrite: switchyard rewrite-diff <entryID>
nonisolated enum SplitPlainText: PlainTextRenderer {
    static let command = "split"

    static func render(_ context: PlainTextContext) -> String? {
        guard let first = context.result["first"]?.string,
              let second = context.result["second"]?.string
        else { return nil }
        let commit = HistoryPlainText.positionals(
            context.arguments, valueFlags: ["--first", "--second"]).first
        let name = commit.map { " \(HistoryPlainText.short($0))" } ?? ""
        let line = "Split\(name) into 2 commits: \(HistoryPlainText.short(first)), \(HistoryPlainText.short(second))"
        return ([line] + HistoryPlainText.tail(context.result, head: nil)).joined(separator: "\n")
    }
}
