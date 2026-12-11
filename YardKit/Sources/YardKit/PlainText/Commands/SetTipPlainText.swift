// SetTipPlainText.swift — plain text for `switchyard set-tip` (#0743 stub; tailored by its #0742 child).

/// Returns nil until tailored, so `GenericPlainText` renders the payload.
/// See the pattern comment in `PlainText/PlainTextRenderer.swift`.
nonisolated enum SetTipPlainText: PlainTextRenderer {
    static let command = "set-tip"

    static func render(_ context: PlainTextContext) -> String? {
        nil
    }
}
