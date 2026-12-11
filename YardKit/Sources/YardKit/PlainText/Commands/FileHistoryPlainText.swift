// FileHistoryPlainText.swift — plain text for `switchyard file-history` (#0743 stub; tailored by its #0742 child).

/// Returns nil until tailored, so `GenericPlainText` renders the payload.
/// See the pattern comment in `PlainText/PlainTextRenderer.swift`.
nonisolated enum FileHistoryPlainText: PlainTextRenderer {
    static let command = "file-history"

    static func render(_ context: PlainTextContext) -> String? {
        nil
    }
}
