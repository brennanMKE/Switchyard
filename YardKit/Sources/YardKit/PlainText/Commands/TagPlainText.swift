// TagPlainText.swift — plain text for `switchyard tag` (#0768).
///
///     Created tag v1.0 at 1a2b3c4
///     Created annotated tag v1.0 (tag object 1a2b3c4)
///     Deleted tag 'v1.0' (was 1a2b3c4)              (--delete)
nonisolated enum TagPlainText: PlainTextRenderer {
    static let command = "tag"

    static func render(_ context: PlainTextContext) -> String? {
        let result = context.result
        guard let ref = result["ref"]?.string, let oid = result["oid"]?.string else { return nil }
        let name = ref.hasPrefix("refs/tags/") ? String(ref.dropFirst("refs/tags/".count)) : ref
        let short = oid.prefix(7)
        if context.arguments.contains("--delete") {
            return "Deleted tag '\(name)' (was \(short))"
        }
        return result["annotated"]?.bool == true
            ? "Created annotated tag \(name) (tag object \(short))"
            : "Created tag \(name) at \(short)"
    }
}
