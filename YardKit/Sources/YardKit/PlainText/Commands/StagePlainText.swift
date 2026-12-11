// StagePlainText.swift — plain text for `switchyard stage` (#0772).

/// The payload echoes the selection, as `paths` or `hunks`:
///
///     staged: a.txt, b.txt
///     staged hunks: 1a2b3c, 4d5e6f
nonisolated enum StagePlainText: PlainTextRenderer {
    static let command = "stage"

    static func render(_ context: PlainTextContext) -> String? {
        let result = context.result
        let label: String
        let items: [JSONValue]
        if let paths = result["paths"]?.array {
            label = "staged"
            items = paths
        } else if let hunks = result["hunks"]?.array {
            label = "staged hunks"
            items = hunks
        } else {
            return nil
        }
        let names = items.compactMap(\.string)
        guard names.count == items.count else { return nil }
        return names.isEmpty ? "Nothing staged" : "\(label): \(names.joined(separator: ", "))"
    }
}
