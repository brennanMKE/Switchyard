// RebaseOntoPlainText.swift — plain text for `switchyard rebase-onto` (#0743 stub; tailored by its #0742 child).

/// Returns nil until tailored, so `GenericPlainText` renders the payload.
/// See the pattern comment in `PlainText/PlainTextRenderer.swift`.
nonisolated enum RebaseOntoPlainText: PlainTextRenderer {
    static let command = "rebase-onto"

    static func render(_ context: PlainTextContext) -> String? {
        nil
    }
}
