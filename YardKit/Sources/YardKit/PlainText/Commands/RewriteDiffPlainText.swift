// RewriteDiffPlainText.swift — plain text for `switchyard rewrite-diff` (#0743 stub; tailored by its #0742 child).

/// Returns nil until tailored, so `GenericPlainText` renders the payload.
/// See the pattern comment in `PlainText/PlainTextRenderer.swift`.
nonisolated enum RewriteDiffPlainText: PlainTextRenderer {
    static let command = "rewrite-diff"

    static func render(_ context: PlainTextContext) -> String? {
        nil
    }
}
