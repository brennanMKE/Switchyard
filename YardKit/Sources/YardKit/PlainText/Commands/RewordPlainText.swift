// RewordPlainText.swift — plain text for `switchyard reword` (#0742).

/// What a person sees after a reword, modelled on git's one-line reports:
///
///     Reworded 1a2b3c4
///     HEAD is now 5d6e7f8
///     See the rewrite: switchyard rewrite-diff 01JABCDEFGHJKMNPQRSTVWXYZ0
///
/// The payload carries only the branch's new head and the journal entry, so
/// the reworded commit is named as the caller named it (its first positional).
nonisolated enum RewordPlainText: PlainTextRenderer {
    static let command = "reword"

    static func render(_ context: PlainTextContext) -> String? {
        HistoryPlainText.rewrite(
            context, verb: "Reworded", valueFlags: ["--message"])
    }
}

/// Shared helpers for the history-rewrite renderers (#0742 batch C):
/// short oids, the caller's positional arguments, and the head/entry lines
/// every rewrite reports.
nonisolated enum HistoryPlainText {

    /// A full 40- or 64-character hex oid shortened to 7; anything else (a
    /// ref name, `HEAD~2`, an already-short sha) unchanged.
    static func short(_ text: String) -> String {
        let isHex = text.allSatisfy(\.isHexDigit)
        return isHex && (text.count == 40 || text.count == 64) ? String(text.prefix(7)) : text
    }

    /// The positional arguments after the command name, skipping flags and
    /// the values of the named value-taking flags.
    static func positionals(_ arguments: [String], valueFlags: Set<String>) -> [String] {
        var result: [String] = []
        var index = 1
        while index < arguments.count {
            let token = arguments[index]
            if valueFlags.contains(token) {
                index += 2
                continue
            }
            if !token.hasPrefix("-") { result.append(token) }
            index += 1
        }
        return result
    }

    /// The value of a value-taking flag, if present.
    static func value(of flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    /// `HEAD is now 5d6e7f8`, plus the rewrite-diff hint when the payload
    /// carries an `entryID`.
    static func tail(_ result: JSONValue, head: String?) -> [String] {
        var lines: [String] = []
        if let head { lines.append("HEAD is now \(short(head))") }
        if let entry = result["entryID"]?.string {
            lines.append("See the rewrite: switchyard rewrite-diff \(entry)")
        }
        return lines
    }

    /// The common shape: `<Verb> <commit>`, then the head and entry lines.
    static func rewrite(
        _ context: PlainTextContext, verb: String, valueFlags: Set<String> = [],
        suffix: String = ""
    ) -> String? {
        guard let head = context.result["head"]?.string else { return nil }
        let target = positionals(context.arguments, valueFlags: valueFlags).first.map(short)
        let first = target.map { "\(verb) \($0)\(suffix)" } ?? "\(verb)\(suffix)"
        return ([first] + tail(context.result, head: head)).joined(separator: "\n")
    }
}
