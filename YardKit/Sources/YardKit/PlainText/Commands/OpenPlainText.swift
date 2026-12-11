// OpenPlainText.swift — plain text for `switchyard open` (#0786).

/// `Opened /path/to/repo` when the window was not on screen, `Focused
/// /path/to/repo` when it already was.
nonisolated enum OpenPlainText: PlainTextRenderer {
    static let command = "open"

    static func render(_ context: PlainTextContext) -> String? {
        guard let path = context.result["path"]?.string,
              let window = context.result["window"]?.string
        else { return nil }
        switch window {
        case "opened": return "Opened \(path)"
        case "focused": return "Focused \(path)"
        default: return nil
        }
    }
}
