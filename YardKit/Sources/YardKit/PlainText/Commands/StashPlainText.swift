// StashPlainText.swift — plain text for `switchyard stash` (#0779).

/// Each subcommand's payload has its own shape, which picks the text:
///
///     stash@{0}: WIP on main                    (list; "No stashes" when empty)
///     Saved stash@{0}: WIP on main              (push)
///     Applied stash 1a2b3c4                     (apply; pop says Popped)
///     Applied stash 1a2b3c4 with conflicts:     (exit 8; the stash is kept)
///       a.txt
///     Dropped stash 1a2b3c4                     (drop)
nonisolated enum StashPlainText: PlainTextRenderer {
    static let command = "stash"

    static func render(_ context: PlainTextContext) -> String? {
        let result = context.result
        if let stashes = result["stashes"]?.array {
            guard !stashes.isEmpty else { return "No stashes" }
            var lines: [String] = []
            for stash in stashes {
                guard let line = line(stash) else { return nil }
                lines.append(line)
            }
            return lines.joined(separator: "\n")
        }
        if let dropped = result["dropped"]?.string {
            return "Dropped stash \(dropped.prefix(7))"
        }
        if let outcome = result["outcome"]?.string, let oid = result["oid"]?.string {
            let subcommand = context.arguments.count > 1 ? context.arguments[1] : ""
            let verb = subcommand == "pop" ? "Popped" : "Applied"
            guard outcome == "conflicted" else { return "\(verb) stash \(oid.prefix(7))" }
            let paths = result["conflictedPaths"]?.array?.compactMap(\.string) ?? []
            return (["\(verb) stash \(oid.prefix(7)) with conflicts (the stash is kept):"]
                + paths.map { "  \($0)" }).joined(separator: "\n")
        }
        if result["name"]?.string != nil, let line = line(result) {
            return "Saved \(line)"
        }
        return nil
    }

    private static func line(_ stash: JSONValue) -> String? {
        guard let name = stash["name"]?.string, let message = stash["message"]?.string else {
            return nil
        }
        return "\(name): \(message)"
    }
}
