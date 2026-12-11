// SwitchPlainText.swift — plain text for `switchyard switch` (#0782).

/// git switch's own messages:
///
///     Switched to branch 'feature'
///     Switched to a new branch 'feature', tracking it    (--track)
///     HEAD is now at 1a2b3c4                             (--detach)
nonisolated enum SwitchPlainText: PlainTextRenderer {
    static let command = "switch"

    static func render(_ context: PlainTextContext) -> String? {
        let result = context.result
        guard let head = result["head"]?.string,
              let operation = result["operation"]?.string
        else { return nil }
        let branch = result["branch"]?.string
        switch (operation, branch) {
        case let ("switch-track", branch?):
            return "Switched to a new branch '\(branch)', tracking its remote branch"
        case let (_, branch?):
            return "Switched to branch '\(branch)'"
        default:
            return "HEAD is now at \(head.prefix(7))"
        }
    }
}
