// ReorderPlainText.swift — plain text for `switchyard reorder` (#0743 stub; tailored by its #0742 child).

/// Returns nil until tailored, so `GenericPlainText` renders the payload.
/// See the pattern comment in `PlainText/PlainTextRenderer.swift`.
nonisolated enum ReorderPlainText: PlainTextRenderer {
    static let command = "reorder"

    static func render(_ context: PlainTextContext) -> String? {
        nil
    }
}
