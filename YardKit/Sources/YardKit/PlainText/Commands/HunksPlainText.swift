// HunksPlainText.swift — plain text for `switchyard hunks` (#0750, parent #0742).

/// One block per file, each hunk on its own line with the id `split` and
/// `stage` take, then git's `@@` header.
///
///     src/a.swift
///       3f2a1b  @@ -1,2 +1,3 @@ func a()
///     new.txt (renamed from old.txt)
///       binary
///
/// An empty diff prints "no changes".
nonisolated enum HunksPlainText: PlainTextRenderer {
    static let command = "hunks"

    static func render(_ context: PlainTextContext) -> String? {
        guard let files = context.result.array else { return nil }
        if files.isEmpty { return "no changes" }
        var lines: [String] = []
        for file in files {
            guard let path = file["path"]?.string else { return nil }
            if let oldPath = file["oldPath"]?.string, oldPath != path {
                lines.append("\(path) (renamed from \(oldPath))")
            } else {
                lines.append(path)
            }
            let hunks = file["hunks"]?.array ?? []
            if file["isBinary"]?.bool == true {
                lines.append("  binary")
            } else if hunks.isEmpty {
                if let old = file["oldMode"]?.string, let new = file["newMode"]?.string {
                    lines.append("  mode \(old) -> \(new)")
                } else {
                    lines.append("  no hunks")
                }
            }
            for hunk in hunks {
                let id = hunk["id"]?.string ?? ""
                let header = hunk["header"]?.string ?? ""
                lines.append("  \(id)  \(header)")
            }
        }
        return lines.joined(separator: "\n")
    }
}
