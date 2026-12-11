// CherryPickPlainText.swift — plain text for `switchyard cherry-pick` (#0743 stub; tailored by its #0742 child).

/// Returns nil until tailored, so `GenericPlainText` renders the payload.
/// See the pattern comment in `PlainText/PlainTextRenderer.swift`.
nonisolated enum CherryPickPlainText: PlainTextRenderer {
    static let command = "cherry-pick"

    static func render(_ context: PlainTextContext) -> String? {
        nil
    }
}
