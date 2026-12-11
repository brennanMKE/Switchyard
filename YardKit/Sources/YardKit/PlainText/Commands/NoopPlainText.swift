// NoopPlainText.swift — plain text for `switchyard noop` (#0743 stub; tailored by its #0742 child).

/// Returns nil until tailored, so `GenericPlainText` renders the payload.
/// See the pattern comment in `PlainText/PlainTextRenderer.swift`.
nonisolated enum NoopPlainText: PlainTextRenderer {
    static let command = "noop"

    static func render(_ context: PlainTextContext) -> String? {
        nil
    }
}
