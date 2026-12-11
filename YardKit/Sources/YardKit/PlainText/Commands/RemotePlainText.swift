// RemotePlainText.swift — plain text for `switchyard remote` (#0785).

/// `list` reads as `git remote -v`, names padded to one column:
///
///     origin    git@example.com:a/b.git (fetch)
///     origin    git@example.com:a/b.git (push)
///
/// The other subcommands are one line, with the affected branches under it:
///
///     Added remote origin: <url>          (set-url: Set URL of origin: <url>)
///     Renamed remote old to new
///       tracking branches: new/main
///       upstream of: main
///     Removed remote origin
///     Pruned from origin:
///       origin/gone
nonisolated enum RemotePlainText: PlainTextRenderer {
    static let command = "remote"

    static func render(_ context: PlainTextContext) -> String? {
        let result = context.result
        if let remotes = result["remotes"]?.array {
            return list(remotes)
        }
        if let remote = result["remote"], let name = remote["name"]?.string {
            let url = remote["fetchURL"]?.string ?? "(no URL)"
            let subcommand = context.arguments.count > 1 ? context.arguments[1] : ""
            return subcommand == "set-url"
                ? "Set URL of \(name): \(url)"
                : "Added remote \(name): \(url)"
        }
        if let name = result["name"]?.string, let previous = result["previousName"]?.string {
            return (["Renamed remote \(previous) to \(name)"] + branchLines(result))
                .joined(separator: "\n")
        }
        if let removed = result["removed"]?.string {
            return (["Removed remote \(removed)"] + branchLines(result)).joined(separator: "\n")
        }
        if let remote = result["remote"]?.string, let pruned = result["pruned"]?.array {
            let names = pruned.compactMap(\.string)
            guard !names.isEmpty else { return "Nothing to prune on \(remote)" }
            return (["Pruned from \(remote):"] + names.map { "  \($0)" }).joined(separator: "\n")
        }
        return nil
    }

    private static func list(_ remotes: [JSONValue]) -> String? {
        guard !remotes.isEmpty else { return "No remotes" }
        var rows: [(name: String, url: String, kind: String)] = []
        for remote in remotes {
            guard let name = remote["name"]?.string else { return nil }
            rows.append((name, remote["fetchURL"]?.string ?? "(no URL)", "fetch"))
            for push in remote["pushURLs"]?.array?.compactMap(\.string) ?? [] {
                rows.append((name, push, "push"))
            }
        }
        let width = rows.map(\.name.count).max() ?? 0
        return rows.map { row in
            row.name.padding(toLength: width, withPad: " ", startingAt: 0) + "  \(row.url) (\(row.kind))"
        }.joined(separator: "\n")
    }

    private static func branchLines(_ result: JSONValue) -> [String] {
        var lines: [String] = []
        let tracking = result["trackingBranches"]?.array?.compactMap(\.string) ?? []
        if !tracking.isEmpty { lines.append("  tracking branches: \(tracking.joined(separator: ", "))") }
        let upstreamOf = result["upstreamOf"]?.array?.compactMap(\.string) ?? []
        if !upstreamOf.isEmpty { lines.append("  upstream of: \(upstreamOf.joined(separator: ", "))") }
        return lines
    }
}
