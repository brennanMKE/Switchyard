// MergePlainText.swift — plain text for `switchyard merge` (#0742).

/// Modelled on git's `Fast-forward` / `Merge made by …` lines:
///
///     Fast-forward to feature
///     HEAD is now 5d6e7f8
///
///     Merge made: feature into HEAD
///     HEAD is now 5d6e7f8
nonisolated enum MergePlainText: PlainTextRenderer {
    static let command = "merge"

    static func render(_ context: PlainTextContext) -> String? {
        guard let head = context.result["head"]?.string,
              let fastForwarded = context.result["fastForwarded"]?.bool
        else { return nil }
        let branch = HistoryPlainText.positionals(context.arguments, valueFlags: ["--message"]).first
        let first: String
        if fastForwarded {
            first = branch.map { "Fast-forward to \($0)" } ?? "Fast-forward"
        } else {
            first = branch.map { "Merge made: \($0) into HEAD" } ?? "Merge made"
        }
        return [first, "HEAD is now \(HistoryPlainText.short(head))"].joined(separator: "\n")
    }
}
