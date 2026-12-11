// RebaseOntoPlainText.swift — plain text for `switchyard rebase-onto` (#0742).

/// The payload has no replayed-commit count, so the line names the base:
///
///     Rebased onto 9f8e7d6
///     HEAD is now 5d6e7f8
///     See the rewrite: switchyard rewrite-diff <entryID>
nonisolated enum RebaseOntoPlainText: PlainTextRenderer {
    static let command = "rebase-onto"

    static func render(_ context: PlainTextContext) -> String? {
        HistoryPlainText.rewrite(context, verb: "Rebased onto")
    }
}
