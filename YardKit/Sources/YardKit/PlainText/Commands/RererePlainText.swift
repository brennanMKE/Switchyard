// RererePlainText.swift — plain text for `switchyard rerere status` (#0763, parent #0742).

import Foundation

/// Whether rerere is on, then one line per conflict it knows: its state, a
/// short conflict id, and the live paths (marked where the resolution was
/// replayed).
///
///     rerere enabled
///     recorded  1a2b3c4d  src/a.swift (replayed), src/b.swift
///     known     5e6f7a8b
///
/// No entries prints "no recorded resolutions" after the first line.
nonisolated enum RererePlainText: PlainTextRenderer {
    static let command = "rerere"

    static func render(_ context: PlainTextContext) -> String? {
        let result = context.result
        guard let enabled = result["enabled"]?.bool, let entries = result["entries"]?.array else {
            return nil
        }
        var lines = [enabled ? "rerere enabled" : "rerere disabled"]
        if entries.isEmpty {
            lines.append("no recorded resolutions")
        }
        for entry in entries {
            guard let id = entry["conflictID"]?.string else { return nil }
            let state = entry["state"]?.string ?? ""
            let replayed = Set(entry["replayedPaths"]?.array?.compactMap(\.string) ?? [])
            let paths = (entry["paths"]?.array?.compactMap(\.string) ?? [])
                .map { replayed.contains($0) ? "\($0) (replayed)" : $0 }
            var line = state.padding(toLength: 8, withPad: " ", startingAt: 0) + "  " + id.prefix(8)
            if !paths.isEmpty { line += "  " + paths.joined(separator: ", ") }
            lines.append(line)
        }
        return lines.joined(separator: "\n")
    }
}
