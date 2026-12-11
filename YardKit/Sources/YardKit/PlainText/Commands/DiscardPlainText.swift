// DiscardPlainText.swift — plain text for `switchyard discard` (#0775).

/// The payload echoes the selection, as `paths` or `hunks`:
///
///     discarded: a.txt, b.txt
///     discarded hunks: 1a2b3c, 4d5e6f
nonisolated enum DiscardPlainText: PlainTextRenderer {
    static let command = "discard"

    static func render(_ context: PlainTextContext) -> String? {
        let result = context.result
        let label: String
        let items: [JSONValue]
        if let paths = result["paths"]?.array {
            label = "discarded"
            items = paths
        } else if let hunks = result["hunks"]?.array {
            label = "discarded hunks"
            items = hunks
        } else {
            return nil
        }
        let names = items.compactMap(\.string)
        guard names.count == items.count else { return nil }
        return names.isEmpty ? "Nothing discarded" : "\(label): \(names.joined(separator: ", "))"
    }
}
