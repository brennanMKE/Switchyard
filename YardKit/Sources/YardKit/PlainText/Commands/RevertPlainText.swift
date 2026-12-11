// RevertPlainText.swift — plain text for `switchyard revert` (#0742).

///     Reverted 1a2b3c4
///     HEAD is now 5d6e7f8
nonisolated enum RevertPlainText: PlainTextRenderer {
    static let command = "revert"

    static func render(_ context: PlainTextContext) -> String? {
        HistoryPlainText.rewrite(context, verb: "Reverted")
    }
}
