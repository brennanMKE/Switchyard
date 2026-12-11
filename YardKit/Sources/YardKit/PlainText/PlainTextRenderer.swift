// PlainTextRenderer.swift — the per-command plain-text hook (#0743, parent #0742).

import Foundation

// MARK: - How to add a tailored renderer (the pattern every #0744–#0786 child copies)
//
// Every command already has its own file, `PlainText/Commands/<Name>PlainText.swift`,
// and is already listed in `PlainTextRegistry.renderers`. A child edits ONLY that
// one file: replace the stub body of `render(_:)` with text built from
// `context.result`. Return nil (the stub's behaviour) to fall back to
// `GenericPlainText`, which prints the payload as `key: value` lines, indented
// lists and tables — readable, never JSON. Copy `WhereamiPlainText.swift`:
//
//     nonisolated enum StatusPlainText: PlainTextRenderer {
//         static let command = "status"
//         static func render(_ context: PlainTextContext) -> String? {
//             let result = context.result          // the envelope's `result`, as JSON
//             guard let files = result["files"]?.array else { return nil }
//             return files.map { $0["path"]?.string ?? "" }.joined(separator: "\n")
//         }
//     }
//
// Rules: read only `context` (no I/O, no git, no app); return text WITHOUT a
// trailing newline (the caller adds one); missing or unexpected fields return
// nil rather than trapping, so the generic rendering covers them. The JSON
// envelope (`--json`) is never affected by anything here — both renderings
// come from the same payload, which is why they cannot disagree in content.
// A streaming command (`watch`) also implements `renderEvent(_:)`: one line
// per NDJSON event. Unit tests go in `Tests/YardKitTests/PlainText/`.

/// What a renderer reads: the command's decoded `result` and the argv it ran
/// with (after `--json` and `--agent` are removed), for a command whose text
/// depends on a flag.
public struct PlainTextContext: Sendable {
    public let command: String
    public let arguments: [String]
    public let result: JSONValue

    public init(command: String, arguments: [String] = [], result: JSONValue) {
        self.command = command
        self.arguments = arguments
        self.result = result
    }
}

/// One command's plain-text rendering of its success payload.
public protocol PlainTextRenderer: SendableMetatype {
    /// The `CommandSpec.name` this renders — `"whereami"`, `"wt where"`.
    static var command: String { get }

    /// The text a person at a terminal sees, without a trailing newline;
    /// nil to use `GenericPlainText`.
    static func render(_ context: PlainTextContext) -> String?

    /// One line for one streamed event (`watch`); nil to use the generic one-line form.
    static func renderEvent(_ event: JSONValue) -> String?
}

extension PlainTextRenderer {
    public static func renderEvent(_ event: JSONValue) -> String? { nil }
}

// MARK: - The output decision, made once (main.swift is its only production caller)

public enum PlainTextOutput {
    /// Commands whose stdout is printed exactly as produced in both modes:
    /// `schema` is a JSON Schema document, `skill` is markdown, and `hook`
    /// output belongs to git.
    static let passthroughCommands: Set<String> = ["schema", "skill", HookArm.commandName]

    /// True when the caller asked for JSON: a global `--json` anywhere on the
    /// line (not as the value of a value-taking flag) — the same rule
    /// `removingGlobalJSONFlag` applies when it strips it.
    public static func wantsJSON(_ arguments: [String]) -> Bool {
        guard arguments.first != HookArm.commandName else { return false }
        return removingGlobalJSONFlag(arguments).count != arguments.count
    }

    /// The command name a renderer is keyed by: `wt where` for a two-word
    /// spec, else the first argument. Nil for an empty argv.
    static func commandKey(_ arguments: [String]) -> (key: String, rest: [String])? {
        var rest = removingGlobalJSONFlag(arguments)
        if case let .success(extracted) = AgentFlag.extract(rest) { rest = extracted.rest }
        guard let first = rest.first else { return nil }
        if rest.count > 1, specNames.contains("\(first) \(rest[1])") {
            return ("\(first) \(rest[1])", rest)
        }
        return (first, rest)
    }

    private static let specNames: Set<String> = Set(CommandRegistry.all.map(\.name))

    /// Turns what `dispatch` produced (the JSON contract) into what a person
    /// sees when `--json` was not passed. A failure envelope becomes
    /// `error: <message>` / `hint: <hint>` on stderr with stdout empty; a
    /// success envelope becomes its command's plain text; anything that is
    /// not an envelope (help, version, skill, schema) passes through.
    public static func render(
        stdout: String, stderr: String, arguments: [String]
    ) -> (stdout: String, stderr: String) {
        let keyed = commandKey(arguments)
        if let keyed, passthroughCommands.contains(keyed.key) { return (stdout, stderr) }
        let trimmed = stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let envelope = JSONValue.parse(Data(trimmed.utf8)),
              envelope["schemaVersion"]?.int != nil,
              let ok = envelope["ok"]?.bool
        else { return (stdout, stderr) }

        guard ok else {
            let error = envelope["error"]
            var text = "error: \(error?["message"]?.string ?? error?["code"]?.string ?? "request failed")\n"
            if let hint = error?["hint"]?.string, !hint.isEmpty {
                text += "hint: \(hint)\n"
            }
            return ("", text)
        }

        let result = envelope["result"] ?? .null
        let context = PlainTextContext(
            command: keyed?.key ?? "", arguments: keyed?.rest ?? [], result: result)
        let text = PlainTextRegistry.renderer(for: context.command)?.render(context)
            ?? GenericPlainText.render(result, fieldOrder: fieldOrder(for: context.command))
        return (text.isEmpty ? "" : text + "\n", stderr)
    }

    /// One streamed NDJSON line (`watch`) as one plain line. A line that is
    /// not JSON passes through unchanged.
    public static func renderStreamLine(_ line: String, arguments: [String]) -> String {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let event = JSONValue.parse(Data(trimmed.utf8)) else { return line }
        let key = commandKey(arguments)?.key ?? ""
        let text = PlainTextRegistry.renderer(for: key)?.renderEvent(event)
            ?? GenericPlainText.oneLine(event)
        return text + "\n"
    }

    /// The payload fields in the order the command's spec declares them, so
    /// the generic rendering reads in the documented order.
    static func fieldOrder(for command: String) -> [String] {
        CommandRegistry.all.first { $0.name == command }?.payload?.fields.map(\.name) ?? []
    }
}
