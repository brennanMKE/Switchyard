// ReviewPlainText.swift — plain text for `switchyard review` (#0742).

/// The human's decision in words, their message, each comment, and — for an
/// amend — the edited patch after a blank line:
///
///     Approved: Looks good
///       a.txt:12: rename this
nonisolated enum ReviewPlainText: PlainTextRenderer {
    static let command = "review"

    static func render(_ context: PlainTextContext) -> String? {
        let result = context.result
        guard let decision = result["decision"]?.string else { return nil }
        var first = switch decision {
        case "approve": "Approved"
        case "reject": "Rejected"
        case "amend": "Amended"
        default: decision
        }
        if let message = result["message"]?.string, !message.isEmpty {
            first += ": \(message)"
        }
        var lines = [first]
        for comment in result["comments"]?.array ?? [] {
            let path = comment["path"]?.string ?? "?"
            let location = comment["line"]?.int.map { "\(path):\($0)" } ?? path
            lines.append("  \(location): \(comment["text"]?.string ?? "")")
        }
        if let patch = result["editedPatch"]?.string, !patch.isEmpty {
            lines.append("")
            lines.append(patch.trimmingSuffixNewlines())
        }
        return lines.joined(separator: "\n")
    }
}

private extension String {
    func trimmingSuffixNewlines() -> String {
        var text = self
        while text.hasSuffix("\n") { text.removeLast() }
        return text
    }
}
