// AskPlainText.swift — plain text for `switchyard ask` (#0742).

///     Answered: Ship it
///     Note: after lunch
///
///     Declined
nonisolated enum AskPlainText: PlainTextRenderer {
    static let command = "ask"

    static func render(_ context: PlainTextContext) -> String? {
        let result = context.result
        let first: String
        if result["declined"]?.bool == true {
            first = "Declined"
        } else if let option = result["optionText"]?.string {
            first = "Answered: \(option)"
        } else {
            return nil
        }
        guard let message = result["message"]?.string, !message.isEmpty else { return first }
        return "\(first)\nNote: \(message)"
    }
}
