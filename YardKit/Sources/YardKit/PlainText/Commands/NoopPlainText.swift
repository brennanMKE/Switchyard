// NoopPlainText.swift — plain text for `switchyard noop` (#0742).

/// Prints nothing, deliberately. `noop` is a liveness probe like `true(1)`:
/// exit 0 is the whole answer, and a script running `switchyard noop && …`
/// wants silent stdout. `--json` still prints the success envelope.
nonisolated enum NoopPlainText: PlainTextRenderer {
    static let command = "noop"

    static func render(_ context: PlainTextContext) -> String? {
        ""
    }
}
