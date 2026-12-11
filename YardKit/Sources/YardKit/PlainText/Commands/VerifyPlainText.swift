// VerifyPlainText.swift — plain text for `switchyard verify` (#0743 stub; tailored by its #0742 child).

/// Returns nil until tailored, so `GenericPlainText` renders the payload.
/// See the pattern comment in `PlainText/PlainTextRenderer.swift`.
nonisolated enum VerifyPlainText: PlainTextRenderer {
    static let command = "verify"

    static func render(_ context: PlainTextContext) -> String? {
        nil
    }
}
