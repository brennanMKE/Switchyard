// PullPlainText.swift — plain text for `switchyard pull` (#0777).
///
///     Already up to date.
///     Fast-forward 1a2b3c4..5d6e7f8
nonisolated enum PullPlainText: PlainTextRenderer {
    static let command = "pull"

    static func render(_ context: PlainTextContext) -> String? {
        let result = context.result
        switch result["outcome"]?.string {
        case "upToDate":
            return "Already up to date."
        case "fastForwarded":
            guard let from = result["from"]?.string, let to = result["to"]?.string else { return nil }
            return "Fast-forward \(from.prefix(7))..\(to.prefix(7))"
        default:
            return nil
        }
    }
}
