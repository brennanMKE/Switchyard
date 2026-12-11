// RemotePlainText.swift — plain text for `switchyard remote` (#0743 stub; tailored by its #0742 child).

/// Returns nil until tailored, so `GenericPlainText` renders the payload.
/// See the pattern comment in `PlainText/PlainTextRenderer.swift`.
nonisolated enum RemotePlainText: PlainTextRenderer {
    static let command = "remote"

    static func render(_ context: PlainTextContext) -> String? {
        nil
    }
}
