// CherryPickPlainText.swift — plain text for `switchyard cherry-pick` (#0742).

///     Picked 1a2b3c4
///     HEAD is now 5d6e7f8
nonisolated enum CherryPickPlainText: PlainTextRenderer {
    static let command = "cherry-pick"

    static func render(_ context: PlainTextContext) -> String? {
        HistoryPlainText.rewrite(context, verb: "Picked")
    }
}
