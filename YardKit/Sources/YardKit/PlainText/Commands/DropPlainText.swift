// DropPlainText.swift — plain text for `switchyard drop` (#0742).

///     Dropped 1a2b3c4
///     HEAD is now 5d6e7f8
///     See the rewrite: switchyard rewrite-diff <entryID>
nonisolated enum DropPlainText: PlainTextRenderer {
    static let command = "drop"

    static func render(_ context: PlainTextContext) -> String? {
        HistoryPlainText.rewrite(context, verb: "Dropped")
    }
}
