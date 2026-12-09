// AbsorbServing.swift — the `absorb` arm in `runEngineCommand` (#0061)

import Foundation
import YardGit
import YardKit

/// The whole absorb result, carried in **one** envelope (#0714): the
/// per-hunk plan as `hunks`, in listing order, the rewritten `HEAD` (absent
/// when nothing was rewritten — a `--dry-run`, a nothing-staged refusal, or
/// a plan with no confident hunk) and the two counts a caller branches on
/// without walking `hunks`. A command's stdout is exactly one envelope; only
/// `watch` streams.
struct AbsorbPayload: Encodable, Sendable {
    let hunks: [AbsorbHunkOutcome]
    let head: String?
    let absorbed: Int
    let leftStaged: Int
    /// The journal entry with the absorb's old→new mapping, for
    /// `rewrite-diff` (#0727).
    var entryID: JournalEntryID? = nil

    /// The stable wire keys. `head` and `entryID` are absent when nil — a
    /// plan that touched nothing has no rewritten HEAD to report, and JSON
    /// `null` would invite an unwrapped read.
    private enum CodingKeys: String, CodingKey {
        case hunks, head, absorbed, leftStaged, entryID
    }
}

/// `switchyard absorb` — parses the optional `--dry-run` flag, then resolves
/// `WorktreeContext` for the **caller's** working directory before calling
/// `Absorb.run`. The passed path is the caller's, never
/// `FileManager.default.currentDirectoryPath`, which is the app's.
///
/// The argument grammar is strict: the only accepted tails are `[]` and
/// `["--dry-run"]`. A duplicated flag, an unknown flag, or any other token is
/// refused the way `runYard`'s unknown-subcommand path refuses
/// (`EnvelopeFail(code: .usage, …)`, the human-readable line on stderr,
/// exit 1) — never a default guess and never a silently ignored argument.
/// The refusal happens before any repository access, so it does not depend
/// on where the command was run.
///
/// The exit code is the issue's contract, four values: **0** — absorbed, or
/// nothing to do (nothing staged, no confident hunk, or a `--dry-run`
/// plan); the payload reports the distribution either way. **1** — usage.
/// **4** — request-failed: every failure the issue's table does not name,
/// signing failure included. **8** — blocked on conflicts, with the rebase
/// (or the refusal) named in the envelope.
///
/// The payload is one success envelope whose result is `AbsorbPayload`:
/// every hunk outcome in `hunks`, plus `head` and the absorbed/left-staged
/// counts (#0714 — it was one envelope per hunk and a summary line, which
/// `json.load` refuses as "Extra data").
func runAbsorb(
    arguments: [String],
    workingDirectory: String
) -> (stdout: String, stderr: String, exitCode: ExitCode) {
    let tail = Array(arguments.dropFirst())
    var dryRun = false
    var usageMessage: String?
    switch tail.count {
    case 0:
        break
    case 1 where tail[0] == "--dry-run":
        dryRun = true
    default:
        usageMessage = "absorb takes at most one optional --dry-run flag; got '\(tail.joined(separator: " "))'."
    }
    if let usageMessage {
        let fail = EnvelopeFail(code: .usage, message: usageMessage)
        let human = "[error] \(fail.error.code.rawValue): \(fail.error.message)\n"
        return (stdout: encodeJSON(fail), stderr: human, exitCode: .usage)
    }

    do {
        _ = try WorktreeContext.resolve(path: workingDirectory)
        let result = try Absorb.run(dryRun: dryRun, at: workingDirectory)
        return (stdout: renderAbsorbPayload(result), stderr: "", exitCode: .success)
    } catch let error as WorktreeContext.Error {
        // #0717: outside a repository is exit 6, `repository_error` — the
        // class `WorktreeContext.Error` carries — never `request_failed`.
        return engineFailure(error)
    } catch let error as AbsorbError {
        switch error {
        case .nothingStaged:
            // Nothing to do is a completed command, not a failure — the
            // envelope reports the empty distribution.
            let payload = AbsorbPayload(hunks: [], head: nil, absorbed: 0, leftStaged: 0)
            return (stdout: encodeJSON(Envelope(result: EncodableResult(payload))) + "\n",
                    stderr: "", exitCode: .success)
        case .indexAlreadyConflicted:
            // #0725: refused before anything was touched — the conflicts
            // belong to an earlier operation, never to a stop of ours.
            let fail = EnvelopeFail(code: .blockedOnConflicts, message: String(describing: error))
            let human = "[error] \(fail.error.code.rawValue): \(fail.error.message)\n"
            return (stdout: encodeJSON(fail), stderr: human, exitCode: .blockedOnConflicts)
        case let .blockedOnConflicts(files):
            let message = "absorb blocked on conflicts in "
                + files.map(\.path).joined(separator: ", ")
                + " — the rebase is left in progress and resumable"
            let fail = EnvelopeFail(code: .blockedOnConflicts, message: message)
            let human = "[error] \(fail.error.code.rawValue): \(fail.error.message)\n"
            return (stdout: encodeJSON(fail), stderr: human, exitCode: .blockedOnConflicts)
        case let .signingFailed(reason):
            let fail = EnvelopeFail(code: .requestFailed, message: "signing failed: \(reason)")
            let human = "[error] \(fail.error.code.rawValue): \(fail.error.message)\n"
            return (stdout: encodeJSON(fail), stderr: human, exitCode: .requestFailed)
        }
    } catch {
        let message = String(describing: error)
        let fail = EnvelopeFail(code: .requestFailed, message: message)
        let human = "[error] \(fail.error.code.rawValue): \(fail.error.message)\n"
        return (stdout: encodeJSON(fail), stderr: human, exitCode: .requestFailed)
    }
}

/// Renders `Absorb`'s result as one newline-terminated envelope.
func renderAbsorbPayload(_ result: Absorb) -> String {
    let payload = AbsorbPayload(
        hunks: result.plan.hunks,
        head: result.head,
        absorbed: result.plan.confident.count,
        leftStaged: result.plan.unconfident.count,
        entryID: result.entryID)
    return encodeJSON(Envelope(result: EncodableResult(payload))) + "\n"
}

/// Mirrors `CommandLineRunner.jsonString(_:)`, which is `internal` to
/// `YardKit` and so not reachable from this target.
private func encodeJSON<T: Encodable>(_ value: T) -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting.insert(.sortedKeys)
    guard let data = try? encoder.encode(value),
          let text = String(data: data, encoding: .utf8) else {
        return #"{"schemaVersion":1,"ok":false,"error":{"code":"request_failed","message":"Failed to encode the response."}}"#
    }
    return text
}
