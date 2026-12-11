// WhereamiPlainText.swift — plain text for `switchyard whereami` (#0743; the template).

/// The worked example every #0742 child copies: read fields from
/// `context.result`, build lines, return nil if the payload is not the
/// shape expected so the generic rendering takes over.
///
///     On branch main
///     2 ahead, 1 behind origin/main
///     Merge in progress
///     1 staged, 2 unstaged, 3 untracked, 0 conflicted
///     1 stash
///     HEAD a1b2c3d
nonisolated enum WhereamiPlainText: PlainTextRenderer {
    static let command = "whereami"

    static func render(_ context: PlainTextContext) -> String? {
        let result = context.result
        guard let headOID = result["headOID"]?.string else { return nil }
        var lines: [String] = []

        if let branch = result["branch"]?.string {
            lines.append("On branch \(branch)")
        } else {
            lines.append("HEAD detached at \(headOID)")
        }

        if let upstream = result["upstream"]?.string {
            let ahead = result["ahead"]?.int ?? 0
            let behind = result["behind"]?.int ?? 0
            lines.append(ahead == 0 && behind == 0
                ? "Up to date with \(upstream)"
                : "\(ahead) ahead, \(behind) behind \(upstream)")
        } else if result["branch"]?.string != nil {
            lines.append("No upstream")
        }

        let operations = [
            ("isMidRebase", "Rebase"), ("isMidMerge", "Merge"),
            ("isMidCherryPick", "Cherry-pick"), ("isMidRevert", "Revert"),
        ]
        for (key, name) in operations where result[key]?.bool == true {
            lines.append("\(name) in progress")
        }

        let staged = result["stagedCount"]?.int ?? 0
        let unstaged = result["unstagedCount"]?.int ?? 0
        let untracked = result["untrackedCount"]?.int ?? 0
        let conflicted = result["conflictCount"]?.int ?? 0
        lines.append("\(staged) staged, \(unstaged) unstaged, \(untracked) untracked, \(conflicted) conflicted")

        if let stashes = result["stashCount"]?.int, stashes > 0 {
            lines.append(stashes == 1 ? "1 stash" : "\(stashes) stashes")
        }
        lines.append(headOID.isEmpty ? "No commits yet" : "HEAD \(headOID)")
        return lines.joined(separator: "\n")
    }
}
