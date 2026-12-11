// BlamePlainText.swift — plain text for `switchyard blame` (#0743 stub; tailored by its #0742 child).

/// Returns nil until tailored, so `GenericPlainText` renders the payload.
/// See the pattern comment in `PlainText/PlainTextRenderer.swift`.
nonisolated enum BlamePlainText: PlainTextRenderer {
    static let command = "blame"

    static func render(_ context: PlainTextContext) -> String? {
        nil
    }
}
