// BlamePlainText.swift — plain text for `switchyard blame` (#0784, parent #0742).

import Foundation

/// `git blame` columns: short sha (`^` for a boundary commit), author, the
/// author date in the author's zone, the final line number, then the line.
///
///     a1b2c3d4 (Ada Lovelace 2024-01-02 1) import Foundation
///     ^e4f5a6b (Grace Hopper 2023-12-30 2)
///     00000000 (Not Committed Yet 2024-01-03 3) let x = 1
///
/// A blame with no lines prints "no lines".
nonisolated enum BlamePlainText: PlainTextRenderer {
    static let command = "blame"

    static func render(_ context: PlainTextContext) -> String? {
        guard let lines = context.result["lines"]?.array else { return nil }
        if lines.isEmpty { return "no lines" }
        let authorWidth = lines.map { ($0["author"]?.string ?? "").count }.max() ?? 0
        let numberWidth = String(lines.compactMap { $0["finalLine"]?.int }.max() ?? 0).count
        var output: [String] = []
        for line in lines {
            guard let oid = line["oid"]?.string, let number = line["finalLine"]?.int else { return nil }
            let sha = line["isBoundary"]?.bool == true ? "^" + oid.prefix(7) : String(oid.prefix(8))
            let author = (line["author"]?.string ?? "")
                .padding(toLength: authorWidth, withPad: " ", startingAt: 0)
            let date = day(line["authorTime"]?.int ?? 0, zone: line["authorTimeZone"]?.string ?? "+0000")
            let numberText = String(repeating: " ", count: numberWidth - String(number).count) + String(number)
            let content = line["content"]?.string ?? ""
            output.append("\(sha) (\(author) \(date) \(numberText)) \(content)")
        }
        return output.joined(separator: "\n")
    }

    /// `YYYY-MM-DD` for `seconds` since the epoch in a `±HHMM` zone.
    static func day(_ seconds: Int, zone: String) -> String {
        var offset = 0
        if zone.count == 5, let sign = zone.first, let hhmm = Int(zone.dropFirst()) {
            offset = (hhmm / 100 * 3600 + hhmm % 100 * 60) * (sign == "-" ? -1 : 1)
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: offset) ?? .gmt
        let parts = calendar.dateComponents(
            [.year, .month, .day], from: Date(timeIntervalSince1970: TimeInterval(seconds)))
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
