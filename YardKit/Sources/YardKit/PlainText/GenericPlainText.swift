// GenericPlainText.swift — the fallback rendering for a command with no tailored one (#0743).

import Foundation

/// Renders any payload readably without JSON syntax: an object is
/// `key: value` lines (nested objects indented under their key), a list of
/// scalars is `- item` lines, a list of flat objects is an aligned table,
/// and an empty list or object reads `(none)`. Null members are omitted.
/// Object members follow `fieldOrder` where it names them, then the rest
/// alphabetically, so output is deterministic.
public enum GenericPlainText {
    public static func render(_ value: JSONValue, fieldOrder: [String] = []) -> String {
        if case let .object(members) = value, members.isEmpty { return "" }
        if case .null = value { return "" }
        return lines(value, indent: 0, fieldOrder: fieldOrder).joined(separator: "\n")
    }

    /// One line for one streamed event: `key: value` pairs joined by two
    /// spaces, nested values as compact `key: [n items]` / `key: {…}`.
    public static func oneLine(_ value: JSONValue) -> String {
        guard let members = value.object else { return value.scalarText ?? "" }
        return orderedKeys(members, fieldOrder: ["type", "kind", "event"]).compactMap { key in
            guard let member = members[key] else { return nil }
            switch member {
            case .null: return nil
            case let .array(items): return "\(key): [\(items.count) items]"
            case let .object(inner): return "\(key): {\(oneLine(.object(inner)))}"
            default: return "\(key): \(member.scalarText ?? "")"
            }
        }.joined(separator: "  ")
    }

    static func orderedKeys(_ members: [String: JSONValue], fieldOrder: [String]) -> [String] {
        let ordered = fieldOrder.filter { members[$0] != nil }
        let rest = members.keys.filter { !fieldOrder.contains($0) }.sorted()
        return ordered + rest
    }

    private static func lines(_ value: JSONValue, indent: Int, fieldOrder: [String] = []) -> [String] {
        let pad = String(repeating: " ", count: indent)
        switch value {
        case let .object(members):
            if members.isEmpty { return ["\(pad)(none)"] }
            var out: [String] = []
            for key in orderedKeys(members, fieldOrder: fieldOrder) {
                guard let member = members[key] else { continue }
                out += memberLines(key: key, value: member, indent: indent)
            }
            return out
        case let .array(items):
            return arrayLines(items, indent: indent)
        default:
            return scalarLines(value.scalarText ?? "", indent: indent)
        }
    }

    private static func memberLines(key: String, value: JSONValue, indent: Int) -> [String] {
        let pad = String(repeating: " ", count: indent)
        switch value {
        case .null:
            return []
        case let .string(text) where text.contains("\n"):
            return ["\(pad)\(key):"] + scalarLines(text, indent: indent + 2)
        case let .array(items) where items.isEmpty:
            return ["\(pad)\(key): (none)"]
        case let .object(members) where members.isEmpty:
            return ["\(pad)\(key): (none)"]
        case .array, .object:
            return ["\(pad)\(key):"] + lines(value, indent: indent + 2)
        default:
            return ["\(pad)\(key): \(value.scalarText ?? "")"]
        }
    }

    private static func scalarLines(_ text: String, indent: Int) -> [String] {
        let pad = String(repeating: " ", count: indent)
        var text = text
        while text.hasSuffix("\n") { text.removeLast() }
        return text.split(separator: "\n", omittingEmptySubsequences: false).map { "\(pad)\($0)" }
    }

    private static func arrayLines(_ items: [JSONValue], indent: Int) -> [String] {
        let pad = String(repeating: " ", count: indent)
        if items.isEmpty { return ["\(pad)(none)"] }
        if items.allSatisfy(\.isScalar) {
            return items.map { "\(pad)- \($0.scalarText ?? "")" }
        }
        let objects = items.compactMap(\.object)
        if objects.count == items.count, objects.allSatisfy({ $0.values.allSatisfy(\.isScalar) }) {
            return table(objects, indent: indent)
        }
        // Mixed or nested: each item as a block, its first line marked "- ".
        var out: [String] = []
        for item in items {
            var block = lines(item, indent: indent + 2)
            if !block.isEmpty {
                block[0] = pad + "- " + String(block[0].dropFirst(indent + 2))
            }
            out += block
        }
        return out
    }

    /// An aligned table: one header row of keys, one row per object. Columns
    /// are the union of keys, alphabetical; a missing or null cell is blank.
    private static func table(_ rows: [[String: JSONValue]], indent: Int) -> [String] {
        let pad = String(repeating: " ", count: indent)
        let columns = Array(Set(rows.flatMap(\.keys))).sorted()
        let cells: [[String]] = rows.map { row in
            columns.map { column in
                (row[column]?.scalarText ?? "").replacingOccurrences(of: "\n", with: " ")
            }
        }
        let widths = columns.indices.map { index in
            max(columns[index].count, cells.map { $0[index].count }.max() ?? 0)
        }
        func line(_ values: [String]) -> String {
            let padded = values.enumerated().map { index, value in
                index == values.count - 1
                    ? value
                    : value.padding(toLength: widths[index], withPad: " ", startingAt: 0)
            }
            return pad + padded.joined(separator: "  ")
        }
        return [line(columns.map { $0.uppercased() })] + cells.map(line)
    }
}
