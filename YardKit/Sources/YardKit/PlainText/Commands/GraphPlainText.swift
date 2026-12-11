// GraphPlainText.swift — plain text for `switchyard graph` (#0752, parent #0742).

/// `git log --graph --oneline` style lanes, one row per commit: `*` marks
/// the commit's lane, `|` each other lane still waiting on a parent, then the
/// short sha. git's connector rows (`|\`, `|/`) are not drawn.
///
///     * e4f5a6b
///     | * c3d4e5f
///     * | a1b2c3d
///     * 0a1b2c3
///
/// An empty graph prints "no commits".
nonisolated enum GraphPlainText: PlainTextRenderer {
    static let command = "graph"

    static func render(_ context: PlainTextContext) -> String? {
        guard let rows = context.result.array else { return nil }
        if rows.isEmpty { return "no commits" }
        // Lane -> the oid that lane is waiting for.
        var waiting: [Int: String] = [:]
        var lines: [String] = []
        for row in rows {
            guard let oid = row["oid"]?.string, let lane = row["lane"]?.int, lane >= 0 else {
                return nil
            }
            // Lanes converging on this commit end here, so they are not drawn.
            let through = waiting.filter { $0.value != oid }.keys
            let width = max(lane, through.max() ?? 0) + 1
            var cells = Array(repeating: " ", count: width)
            for active in through { cells[active] = "|" }
            cells[lane] = "*"
            lines.append(cells.joined(separator: " ") + " " + String(oid.prefix(7)))

            waiting = waiting.filter { $0.key != lane && $0.value != oid }
            let parents = row["parents"]?.array?.compactMap(\.string) ?? []
            let parentLanes = row["parentLanes"]?.array?.compactMap(\.int) ?? []
            for (parent, parentLane) in zip(parents, parentLanes) where parentLane >= 0 {
                waiting[parentLane] = parent
            }
        }
        return lines.joined(separator: "\n")
    }
}
