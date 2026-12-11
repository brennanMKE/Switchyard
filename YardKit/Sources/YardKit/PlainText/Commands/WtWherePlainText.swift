// WtWherePlainText.swift — plain text for `switchyard wt where` (#0743 stub; tailored by its #0742 child).

/// Returns nil until tailored, so `GenericPlainText` renders the payload.
/// See the pattern comment in `PlainText/PlainTextRenderer.swift`.
nonisolated enum WtWherePlainText: PlainTextRenderer {
    static let command = "wt where"

    static func render(_ context: PlainTextContext) -> String? {
        nil
    }
}
