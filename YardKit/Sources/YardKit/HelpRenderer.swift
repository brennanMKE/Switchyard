// HelpRenderer.swift

import Foundation

/// Renders a `CommandSpec` into human-readable help text.
///
/// Pure function: no I/O, no printing, no argument parsing. Given a spec it returns
/// the exact same `String` every time so callers can assert against the output.
public nonisolated func renderHelp(for spec: CommandSpec) -> String {
    var lines: [String] = []

    // Header.
    let desc: String?
    if !spec.summary.isEmpty {
        desc = spec.summary
    } else {
        desc = nil
    }

    if let desc {
        lines.append("\(spec.name) — \(desc)")
    } else {
        lines.append(spec.name)
    }

    // Usage (#0449): the synopsis, positionals included.
    if !spec.usage.isEmpty {
        lines.append("")
        lines.append("Usage: \(ServiceNames.cliName) \(spec.usage)")
    }

    // Flags.
    if !spec.flags.isEmpty {
        lines.append("")
        lines.append("Options:")
        for flag in spec.flags.sorted(by: { $0.long < $1.long }) {
            let flagString = renderFlagLine(flag)
            lines.append("    \(flagString)\t\(flag.help)")
        }
    }

    // Exit codes.
    if !spec.exitCodes.isEmpty {
        lines.append("")
        lines.append("Exit codes:")
        for exitCode in spec.exitCodes.sorted(by: { $0.code < $1.code }) {
            lines.append("    \(exitCode.code)\t\(exitCode.meaning)")
        }
    }

    return lines.joined(separator: "\n") + "\n"
}

// MARK: - Private helpers

private func renderFlagLine(_ flag: FlagSpec) -> String {
    var result = ""

    if let short = flag.short {
        result += "-\(short), "
    }

    if let argument = flag.argument {
        result += "--\(flag.long) <\(argument)>"
    } else {
        result += "--\(flag.long)"
    }

    return result
}

// MARK: - Top-level help (#0707)

/// The "where to read more" lines `switchyard --help` ends with: an
/// invocation after the program name, and what it prints.
let topLevelHelpPointers: [(invocation: String, meaning: String)] = [
    ("<command> --help", "Show one command's usage, options and exit codes. Also -h."),
    ("skill", "Print the agent skill: every command in full, with workflows."),
    ("schema", "Print the JSON Schema for every command."),
]

/// `switchyard --help` (#0707): `switchyardSpec`'s own help, then every
/// subcommand in `CommandRegistry.all` with its one-line summary in registry
/// order, then `topLevelHelpPointers`. Built from the registry, so a new
/// command is listed with no edit here. Pure, like `renderHelp`.
public nonisolated func renderTopLevelHelp() -> String {
    var out = renderHelp(for: CommandRegistry.switchyardSpec)
    out += "\nCommands:\n"
    for spec in CommandRegistry.all where spec.name != CommandRegistry.switchyardSpec.name {
        out += "    \(spec.name)\t\(spec.summary)\n"
    }
    out += "\nMore:\n"
    for pointer in topLevelHelpPointers {
        out += "    \(ServiceNames.cliName) \(pointer.invocation)\t\(pointer.meaning)\n"
    }
    return out
}
