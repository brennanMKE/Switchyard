// UndoPlainText.swift — plain text for `switchyard undo` (#0780).

/// One block per step, in walk order:
///
///     Undid: commit
///       restored: head, index, worktree
///       not restored: stash:missing
///       HEAD detached: main is checked out in another worktree
///       left alone: feature
nonisolated enum UndoPlainText: PlainTextRenderer {
    static let command = "undo"

    static func render(_ context: PlainTextContext) -> String? {
        guard let steps = context.result["steps"]?.array else { return nil }
        guard !steps.isEmpty else { return "Nothing to undo" }
        var lines: [String] = []
        for step in steps {
            guard let entry = step["entry"]?.string else { return nil }
            if let operation = step["operation"]?.string {
                lines.append("Undid: \(operation)")
            } else {
                lines.append("Undid: entry \(entry)")
            }
            let restored = strings(step["restored"])
            lines.append("  restored: \(restored.isEmpty ? "nothing" : restored.joined(separator: ", "))")
            let notRestored = strings(step["notRestored"])
            if !notRestored.isEmpty {
                lines.append("  not restored: \(notRestored.joined(separator: ", "))")
            }
            if let branch = step["detachedFrom"]?.string {
                lines.append("  HEAD detached: \(branch) is checked out in another worktree")
            }
            let leftAlone = strings(step["leftAlone"])
            if !leftAlone.isEmpty {
                lines.append("  left alone: \(leftAlone.joined(separator: ", "))")
            }
        }
        return lines.joined(separator: "\n")
    }

    private static func strings(_ value: JSONValue?) -> [String] {
        value?.array?.compactMap(\.string) ?? []
    }
}
