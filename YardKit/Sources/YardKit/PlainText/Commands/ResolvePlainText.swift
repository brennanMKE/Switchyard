// ResolvePlainText.swift — plain text for `switchyard resolve` (#0742).

/// What the human chose per path:
///
///     Resolved 2 paths
///       a.txt  ours
///       b.txt  edited — kept both lines
///
/// A cancelled reply says so; an empty list means nothing was conflicted.
nonisolated enum ResolvePlainText: PlainTextRenderer {
    static let command = "resolve"

    static func render(_ context: PlainTextContext) -> String? {
        let result = context.result
        if result["cancelled"]?.bool == true { return "Cancelled; nothing was staged" }
        guard let resolutions = result["resolutions"]?.array else { return nil }
        if resolutions.isEmpty { return "Nothing to resolve" }

        let paths = resolutions.map { $0["path"]?.string ?? "?" }
        let width = paths.map(\.count).max() ?? 0
        var lines = [resolutions.count == 1 ? "Resolved 1 path" : "Resolved \(resolutions.count) paths"]
        for (resolution, path) in zip(resolutions, paths) {
            let padded = path.padding(toLength: width, withPad: " ", startingAt: 0)
            var line = "  \(padded)  \(words(resolution["choice"]?.string))"
            if let note = resolution["note"]?.string, !note.isEmpty { line += " — \(note)" }
            lines.append(line)
        }
        return lines.joined(separator: "\n")
    }

    private static func words(_ choice: String?) -> String {
        switch choice {
        case "useOurs": "ours"
        case "useTheirs": "theirs"
        case "editedContent": "edited"
        case "keepDeletion": "deleted"
        case "keepModification": "kept modified"
        case "renameTakeOurs": "rename, ours"
        case "renameTakeTheirs": "rename, theirs"
        case let other?: other
        case nil: "?"
        }
    }
}
