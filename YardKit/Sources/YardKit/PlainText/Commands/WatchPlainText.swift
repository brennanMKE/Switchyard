// WatchPlainText.swift — plain text for `switchyard watch` (#0742).

/// `watch` streams; each NDJSON event becomes one line:
///
///     #1 refs/heads/main 1a2b3c4 -> 5d6e7f8
///     #2 refs/heads/topic created at 5d6e7f8
///     #3 rewrite (rebase): 3 commits
///     #4 app: action: commit
///
/// There is no final payload on a clean end, so `render` stays nil.
nonisolated enum WatchPlainText: PlainTextRenderer {
    static let command = "watch"

    static func render(_ context: PlainTextContext) -> String? {
        nil
    }

    static func renderEvent(_ event: JSONValue) -> String? {
        guard let sequence = event["sequence"]?.int,
              let kind = event["kind"]?.string,
              let payload = event["payload"]
        else { return nil }
        let prefix = "#\(sequence)"
        switch kind {
        case "journal_observed":
            if let updates = payload["updates"]?.array, !updates.isEmpty {
                return "\(prefix) " + updates.map(update).joined(separator: ", ")
            }
            if let rewrites = payload["rewrites"]?.array {
                let source = payload["source"]?.string.map { " (\($0))" } ?? ""
                let noun = rewrites.count == 1 ? "commit" : "commits"
                return "\(prefix) rewrite\(source): \(rewrites.count) \(noun)"
            }
            return "\(prefix) journal: \(GenericPlainText.oneLine(payload))"
        case "app_event":
            return "\(prefix) app: \(GenericPlainText.oneLine(payload))"
        default:
            return "\(prefix) \(kind): \(GenericPlainText.oneLine(payload))"
        }
    }

    private static func update(_ update: JSONValue) -> String {
        let name = update["refName"]?.string ?? "?"
        let old = update["oldValue"]?.string ?? ""
        let new = update["newValue"]?.string ?? ""
        let isZero: (String) -> Bool = { $0.isEmpty || $0.allSatisfy { $0 == "0" } }
        if isZero(old) { return "\(name) created at \(HistoryPlainText.short(new))" }
        if isZero(new) { return "\(name) deleted" }
        return "\(name) \(HistoryPlainText.short(old)) -> \(HistoryPlainText.short(new))"
    }
}
