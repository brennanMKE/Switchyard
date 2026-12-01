// AgentFlag.swift

import Foundation

/// The global `--agent <name>` flag: which agent ran a `switchyard`
/// invocation, so the journal entry it writes records it (#0646) and the
/// app's undo list (#0623) can say "claude-code" instead of "you".
///
/// **Where the name comes from**, first match wins: `--agent <name>` on the
/// command line; the `SWITCHYARD_AGENT` environment variable;
/// `claude-code` when `CLAUDECODE=1` (Claude Code sets it in every shell it
/// spawns — measured 2026-12-01). The CLI resolves it and forwards it to the
/// app as `--agent <name>` right after the command name; the app's
/// `runEngineCommand` strips it again before any arm parses the tail.
///
/// A name is display text recorded in the journal: letters, digits, `-`,
/// `_` and `.`, at most 64 characters — `docs/provenance.md`'s `Agent-Name`
/// rule, plus `.` for version-suffixed names.
public nonisolated enum AgentFlag {

    /// The flag, as typed.
    public static let flag = "--agent"

    /// The environment variable an agent harness sets to name itself.
    public static let environmentVariable = "SWITCHYARD_AGENT"

    /// The name `CLAUDECODE=1` implies.
    public static let claudeCodeName = "claude-code"

    /// Why `extract` refused.
    public enum Refusal: Error, Equatable, Sendable {
        /// `--agent` was the last token, so it has no value.
        case missingValue
        /// The value breaks the name rule above.
        case invalidName(String)
        /// `--agent` appeared more than once.
        case repeated

        /// The usage message both the CLI and the app print for it.
        public var message: String {
            switch self {
            case .missingValue:
                "--agent takes a name, e.g. --agent claude-code."
            case let .invalidName(name):
                "--agent takes a name of letters, digits, '-', '_' and '.', at most 64 characters; got '\(name)'."
            case .repeated:
                "--agent may be given at most once."
            }
        }
    }

    /// True when `name` satisfies the name rule.
    public static func isValidName(_ name: String) -> Bool {
        !name.isEmpty && name.count <= 64
            // The first character is a letter or digit, so `--agent -- -x`
            // cannot swallow the `--` separator as a name (#0646 review).
            && name.unicodeScalars.first.map { $0.isASCII && CharacterSet.alphanumerics.contains($0) } == true
            && name.unicodeScalars.allSatisfy { scalar in
                scalar.isASCII
                    && (CharacterSet.alphanumerics.contains(scalar) || "-_.".unicodeScalars.contains(scalar))
            }
    }

    /// Splits one `--agent <name>` out of `arguments`, returning the name (or
    /// `nil` when there is none) and the arguments without it.
    ///
    /// Scanning stops at a bare `--`: everything after it is a path. An
    /// `--agent` token that is the value of another value-taking flag
    /// (`commit --message --agent`) is a value, not this flag — the same rule
    /// `removingGlobalJSONFlag` applies to `--json`. `hook` argv is returned
    /// unchanged: it is git's own hook argv, never typed by a caller.
    public static func extract(
        _ arguments: [String]
    ) -> Result<(name: String?, rest: [String]), Refusal> {
        guard arguments.first != HookArm.commandName else { return .success((nil, arguments)) }
        var name: String?
        var rest: [String] = []
        rest.reserveCapacity(arguments.count)
        var index = 0
        var pastSeparator = false
        while index < arguments.count {
            let argument = arguments[index]
            let isFlagValue = index > 0 && valueTakingFlags.contains(arguments[index - 1])
            if argument == "--" { pastSeparator = true }
            guard !pastSeparator, argument == flag, !isFlagValue else {
                rest.append(argument)
                index += 1
                continue
            }
            guard name == nil else { return .failure(.repeated) }
            guard index + 1 < arguments.count else { return .failure(.missingValue) }
            let value = arguments[index + 1]
            guard isValidName(value) else { return .failure(.invalidName(value)) }
            name = value
            index += 2
        }
        return .success((name, rest))
    }

    /// The agent name the environment implies: `SWITCHYARD_AGENT` when it is
    /// a valid name, else `claude-code` under `CLAUDECODE=1`, else `nil`. An
    /// invalid `SWITCHYARD_AGENT` is ignored rather than failing every
    /// command an agent runs.
    public static func name(fromEnvironment environment: [String: String]) -> String? {
        if let value = environment[environmentVariable]?
            .trimmingCharacters(in: .whitespacesAndNewlines), isValidName(value) {
            return value
        }
        if environment["CLAUDECODE"] == "1" { return claudeCodeName }
        return nil
    }

    /// `arguments` (already stripped of `--agent`) as the app receives them:
    /// `--agent <name>` inserted right after the command name when there is
    /// a name, unchanged otherwise.
    public static func forwarding(_ arguments: [String], name: String?) -> [String] {
        guard let name, let command = arguments.first else { return arguments }
        return [command, flag, name] + arguments.dropFirst()
    }
}
