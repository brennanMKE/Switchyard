// PushPlainText.swift — plain text for `switchyard push` (#0778).

/// The payload names the remote and the ref updated there (not the local
/// branch, nor a commit count), so:
///
///     Pushed to origin/main
///     Upstream set to origin/main       (when this push set it)
nonisolated enum PushPlainText: PlainTextRenderer {
    static let command = "push"

    static func render(_ context: PlainTextContext) -> String? {
        let result = context.result
        guard let remote = result["remote"]?.string,
              let remoteRef = result["remoteRef"]?.string
        else { return nil }
        let branch = remoteRef.hasPrefix("refs/heads/")
            ? String(remoteRef.dropFirst("refs/heads/".count))
            : remoteRef
        var lines = ["Pushed to \(remote)/\(branch)"]
        if result["setUpstream"]?.bool == true {
            lines.append("Upstream set to \(remote)/\(branch)")
        }
        return lines.joined(separator: "\n")
    }
}
