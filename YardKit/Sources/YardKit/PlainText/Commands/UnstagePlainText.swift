// UnstagePlainText.swift — plain text for `switchyard unstage` (#0773).

/// The payload echoes the selection, as `paths` or `hunks`:
///
///     unstaged: a.txt, b.txt
///     unstaged hunks: 1a2b3c, 4d5e6f
nonisolated enum UnstagePlainText: PlainTextRenderer {
    static let command = "unstage"

    static func render(_ context: PlainTextContext) -> String? {
        let result = context.result
        let label: String
        let items: [JSONValue]
        if let paths = result["paths"]?.array {
            label = "unstaged"
            items = paths
        } else if let hunks = result["hunks"]?.array {
            label = "unstaged hunks"
            items = hunks
        } else {
            return nil
        }
        let names = items.compactMap(\.string)
        guard names.count == items.count else { return nil }
        return names.isEmpty ? "Nothing unstaged" : "\(label): \(names.joined(separator: ", "))"
    }
}
