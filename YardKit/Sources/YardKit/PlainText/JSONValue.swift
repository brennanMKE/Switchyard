// JSONValue.swift — a decoded JSON value, the payload plain-text renderers read (#0743).

import Foundation

/// Any JSON value, decoded from a command's envelope `result`. Plain-text
/// renderers read this rather than a typed result because the CLI does not
/// link `YardGit`, where most result types live: the payload arrives over XPC
/// as JSON, and this is that JSON. Integers stay `.int` so counts print
/// without a decimal point.
public enum JSONValue: Sendable, Equatable, Decodable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Int.self) {
            self = .int(value)
        } else if let value = try? container.decode(Double.self) {
            self = .double(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }

    /// Parses `data` as one JSON document.
    public static func parse(_ data: Data) -> JSONValue? {
        try? JSONDecoder().decode(JSONValue.self, from: data)
    }

    /// The member named `key` of an object; nil for any other value or a missing key.
    public subscript(key: String) -> JSONValue? {
        if case let .object(members) = self { return members[key] }
        return nil
    }

    public var string: String? {
        if case let .string(value) = self { return value }
        return nil
    }

    public var int: Int? {
        if case let .int(value) = self { return value }
        return nil
    }

    public var bool: Bool? {
        if case let .bool(value) = self { return value }
        return nil
    }

    public var array: [JSONValue]? {
        if case let .array(value) = self { return value }
        return nil
    }

    public var object: [String: JSONValue]? {
        if case let .object(value) = self { return value }
        return nil
    }

    /// True for null, bool, number and string.
    public var isScalar: Bool {
        switch self {
        case .array, .object: false
        default: true
        }
    }

    /// A scalar as text: `true`/`false`, numbers without a trailing `.0`,
    /// strings as-is, null as the empty string. Arrays and objects have no
    /// one-line text and return nil.
    public var scalarText: String? {
        switch self {
        case .null: ""
        case let .bool(value): value ? "true" : "false"
        case let .int(value): String(value)
        case let .double(value):
            value.rounded() == value && abs(value) < 1e15 ? String(Int(value)) : String(value)
        case let .string(value): value
        case .array, .object: nil
        }
    }
}
