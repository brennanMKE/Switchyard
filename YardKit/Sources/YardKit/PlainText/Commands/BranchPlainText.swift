// BranchPlainText.swift — plain text for `switchyard branch` (#0769).

/// One line per subcommand, read from the argv's subcommand:
///
///     Created branch feature at 1a2b3c4
///     Renamed branch old to new (HEAD follows)
///     Deleted branch feature (was 1a2b3c4)
///     Branch 'feature' set up to track 'origin/feature'
nonisolated enum BranchPlainText: PlainTextRenderer {
    static let command = "branch"

    static func render(_ context: PlainTextContext) -> String? {
        let result = context.result
        guard let ref = result["ref"]?.string, let oid = result["oid"]?.string else { return nil }
        let name = shortRef(ref)
        let short = oid.prefix(7)
        let arguments = context.arguments
        switch arguments.count > 1 ? arguments[1] : "" {
        case "create":
            return "Created branch \(name) at \(short)"
        case "rename":
            let old = arguments.count > 2 ? arguments[2] : name
            let follows = result["headFollowed"]?.bool == true ? " (HEAD follows)" : ""
            return "Renamed branch \(old) to \(name)\(follows)"
        case "delete":
            return "Deleted branch \(name) (was \(short))"
        case "upstream":
            guard let upstream = result["upstream"]?.string else { return nil }
            return "Branch '\(name)' set up to track '\(shortRef(upstream))'"
        default:
            return nil
        }
    }

    /// `refs/heads/x` → `x`, `refs/remotes/origin/x` → `origin/x`.
    private static func shortRef(_ ref: String) -> String {
        for prefix in ["refs/heads/", "refs/remotes/"] where ref.hasPrefix(prefix) {
            return String(ref.dropFirst(prefix.count))
        }
        return ref
    }
}
