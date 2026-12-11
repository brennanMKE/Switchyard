// SetTipPlainText.swift — plain text for `switchyard set-tip` (#0742).

///     Branch tip set to 5d6e7f8
nonisolated enum SetTipPlainText: PlainTextRenderer {
    static let command = "set-tip"

    static func render(_ context: PlainTextContext) -> String? {
        guard let head = context.result["head"]?.string else { return nil }
        let lines = ["Branch tip set to \(HistoryPlainText.short(head))"]
            + HistoryPlainText.tail(context.result, head: nil)
        return lines.joined(separator: "\n")
    }
}
