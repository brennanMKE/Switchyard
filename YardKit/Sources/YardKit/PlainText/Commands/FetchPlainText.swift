// FetchPlainText.swift — plain text for `switchyard fetch` (#0776).
///
///     Fetched origin, upstream
nonisolated enum FetchPlainText: PlainTextRenderer {
    static let command = "fetch"

    static func render(_ context: PlainTextContext) -> String? {
        guard let remotes = context.result["remotes"]?.array else { return nil }
        let names = remotes.compactMap(\.string)
        return names.isEmpty ? "No remotes to fetch" : "Fetched \(names.joined(separator: ", "))"
    }
}
