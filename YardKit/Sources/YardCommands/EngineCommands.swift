import Foundation
import YardGit
import YardKit

/// Runs a command that needs the engine, returning the rendered envelope and
/// the exit code — the same pair `runYard` returns, so the app can try this
/// first and fall back to `runYard` for the commands that need no repository.
///
/// Returning `nil` means "not one of mine": it is what lets the app compose
/// this with `runYard` without either side enumerating the other's commands.
///
/// The global `--agent <name>` (#0646) is stripped here, before any arm
/// parses the tail, and bound as `JournalAttribution.agent` for the whole
/// call — so every journal entry the command writes records it.
public func runEngineCommand(
    arguments: [String],
    workingDirectory: String
) -> (stdout: String, stderr: String, exitCode: ExitCode)? {
    switch AgentFlag.extract(removingGlobalJSONFlag(arguments)) {
    case let .failure(refusal):
        return engineUsage(refusal.message)
    case let .success((name, rest)):
        let agent = name.map { JournalEntryMetadata.Agent(name: $0, session: nil) }
        return JournalAttribution.$agent.withValue(agent) {
            runAttributedEngineCommand(arguments: rest, workingDirectory: workingDirectory)
        }
    }
}

/// `runEngineCommand`'s dispatch, once `--json` and `--agent` are gone.
private func runAttributedEngineCommand(
    arguments: [String],
    workingDirectory: String
) -> (stdout: String, stderr: String, exitCode: ExitCode)? {
    guard let command = arguments.first else { return nil }

    switch command {
    case "whereami":
        return runWhereAmI(workingDirectory: workingDirectory)
    case "status":
        return runStatus(workingDirectory: workingDirectory)
    case "conflicts":
        return runConflicts(workingDirectory: workingDirectory)
    case "hunks":
        // A one-flag command: `switchyard hunks --staged` arrives as
        // `["hunks", "--staged"]`. The arm parses the area tail itself so a
        // missing or unknown flag is a usage envelope with exit 1 — never a
        // default guess and never a silent ignore (#0345).
        return runHunks(arguments: arguments, workingDirectory: workingDirectory)
    case "log":
        // Zero or more range arguments: `switchyard log` and
        // `switchyard log main..HEAD` both pass their tail through as
        // `rangeArguments`. No option flags exist on this surface (#0346) —
        // any `-`-prefixed token is refused with a usage envelope, before any
        // repository access, so a flag is never silently ignored and never a
        // default guess.
        return runLog(arguments: arguments, workingDirectory: workingDirectory)
    case "graph":
        // One optional flag: `switchyard graph --limit 20` arrives as
        // `["graph", "--limit", "20"]`. The arm parses the tail itself so a
        // malformed or unknown flag is a usage envelope with exit 1 — never
        // a default guess and never a silent ignore (#0347).
        return runGraph(arguments: arguments, workingDirectory: workingDirectory)
    case "verify":
        // One required revision argument: `switchyard verify HEAD` arrives as
        // `["verify", "HEAD"]`. The arm parses the revision tail itself so a
        // missing, duplicated, or flag-shaped argument is a usage envelope
        // with exit 1 — never a default guess and never a silent ignore
        // (#0348).
        return runVerify(arguments: arguments, workingDirectory: workingDirectory)
    case "absorb":
        // One optional flag: `switchyard absorb --dry-run` arrives as
        // `["absorb", "--dry-run"]`. The arm parses the tail itself so an
        // unknown or duplicated flag is a usage envelope with exit 1 — never
        // a default guess and never a silent ignore (#0061).
        return runAbsorb(arguments: arguments, workingDirectory: workingDirectory)
    case "split":
        // Two required positionals and up to four flags: `switchyard split
        // HEAD <hunkID> --first "msg"` arrives as
        // `["split", "HEAD", "<hunkID>", "--first", "msg"]`. The arm parses
        // the tail itself so an unknown or duplicated flag, a missing flag
        // value, or a wrong positional count is a usage envelope with
        // exit 1 — never a default guess and never a silent ignore (#0062).
        return runSplit(arguments: arguments, workingDirectory: workingDirectory)
    case "reword", "drop", "reorder", "rebase-onto", "set-tip":
        // The history rewrites, one arm: `switchyard reword <commit>
        // --message "msg"`, `switchyard drop <commit>`,
        // `switchyard reorder <commit> --after <ref>`,
        // `switchyard rebase-onto <commit>`, and
        // `switchyard set-tip <commit>` each arrive with the subcommand
        // first. The arm parses the tail itself per subcommand —
        // reword requires --message, reorder requires exactly one of
        // --before/--after, rebase-onto takes only the signing flags, and
        // set-tip takes no flags at all — so a malformed tail is a
        // usage envelope with exit 1, never a default guess and never a
        // silent ignore (#0063, #0362).
        return runRewrite(arguments: arguments, workingDirectory: workingDirectory)
    case "revert", "cherry-pick":
        // Two single-commit replays, one arm: `switchyard revert <commit>`
        // and `switchyard cherry-pick <commit>` each arrive with the
        // subcommand first. The arm parses the tail itself — exactly one
        // positional and at most one signing flag — so a malformed tail is
        // a usage envelope with exit 1, never a default guess and never a
        // silent ignore (#0360).
        return runReplay(arguments: arguments, workingDirectory: workingDirectory)
    case "merge":
        // One required positional and one required intent flag:
        // `switchyard merge feature --no-ff` arrives as
        // `["merge", "feature", "--no-ff"]`. The arm parses the tail itself
        // and requires exactly one of --ff-only/--no-ff — git's silent
        // fast-forward guess is never a default — so a malformed tail is a
        // usage envelope with exit 1, never a default guess and never a
        // silent ignore (#0361).
        return runMerge(arguments: arguments, workingDirectory: workingDirectory)
    case "tag", "branch":
        // Tag and branch management, one arm: `switchyard tag <name>
        // <commit> [--annotate] [--message <m>]` and `switchyard branch
        // create|rename|delete|upstream …` arrive with the command first.
        // The arm parses the tail itself per subcommand — branch requires
        // one of create/rename/delete/upstream with its own positional
        // grammar — so a malformed tail is a usage envelope with exit 1,
        // never a default guess and never a silent ignore (#0363).
        return runRefManage(arguments: arguments, workingDirectory: workingDirectory)
    case "stage", "unstage":
        // Paths or hunk ids, never both (guide §11 decision 37).
        return runStage(arguments: arguments, workingDirectory: workingDirectory)
    case "commit":
        return runCommit(arguments: arguments, workingDirectory: workingDirectory)
    case "discard":
        return runDiscard(arguments: arguments, workingDirectory: workingDirectory)
    case "fetch", "pull", "push":
        return runRemote(arguments: arguments, workingDirectory: workingDirectory)
    case "stash":
        return runStash(arguments: arguments, workingDirectory: workingDirectory)
    case "undo", "redo":
        return runUndo(arguments: arguments, workingDirectory: workingDirectory)
    case "switch":
        return runSwitch(arguments: arguments, workingDirectory: workingDirectory)
    case "file-history":
        return runFileHistory(arguments: arguments, workingDirectory: workingDirectory)
    case "blame":
        return runBlame(arguments: arguments, workingDirectory: workingDirectory)
    case "remote":
        return runRemoteManage(arguments: arguments, workingDirectory: workingDirectory)
    case "rewrite-diff":
        // One required positional, no flags: `switchyard rewrite-diff
        // <journal-entry-id>` arrives as `["rewrite-diff", "<id>"]`. The arm
        // parses the tail itself so an unknown flag or a wrong positional
        // count is a usage envelope with exit 1 — never a default guess and
        // never a silent ignore (#0064). Read-only: no conflict class
        // exists on its surface, so the outcomes map 0/1/4, plus 6 outside a
        // repository (#0717).
        return runRewriteDiff(arguments: arguments, workingDirectory: workingDirectory)
    case "rerere":
        // One required subcommand, `status`, plus at most its `--json` flag:
        // `switchyard rerere status` arrives as `["rerere", "status"]`. The
        // arm parses the tail itself so an unknown subcommand or flag is a
        // usage envelope with exit 1 — never a default guess and never a
        // silent ignore (#0065). Read-only — no `git rerere` subcommand is
        // invoked — so the outcomes map 0/1/4, plus 6 outside a repository
        // (#0717).
        return runRerere(arguments: arguments, workingDirectory: workingDirectory)
    case "wt":
        // A two-token command: `switchyard wt list` arrives as
        // `["wt", "list"]`. Dispatch on the second token so #0228's
        // `wt where` lands beside `wt list` as one more case. A missing or
        // unknown subcommand is this arm's own usage refusal, exit 1 (#0709):
        // returning nil let `runYard` answer "Unknown subcommand 'wt'",
        // which told the caller `wt` itself does not exist.
        guard arguments.count >= 2 else {
            return engineUsage("wt requires a subcommand, list or where; got none.")
        }
        switch arguments[1] {
        case "list":
            return runWorktreeList(workingDirectory: workingDirectory)
        case "where":
            return runWorktreeWhere(workingDirectory: workingDirectory)
        default:
            return engineUsage(
                "Unknown wt subcommand '\(arguments[1])'; wt takes list or where.")
        }
    default:
        return nil
    }
}

/// `switchyard whereami` — resolves `WorktreeContext` for the **caller's**
/// working directory first, before calling `whereAmI`.
///
/// Measured on this branch (mutation 1, round 1): dropping this explicit
/// call does **not** make the not-a-repository test fail any more, because
/// `whereAmI` itself now resolves `WorktreeContext` internally as of #0140
/// (`WhereAmI.swift:149`) — the `do`/`catch` below already catches that. The
/// original justification here ("`whereAmI` does not throw outside a
/// repository") is stale; it predates #0140 and was corrected in the issue's
/// Given 2 on 2026-08-17.
///
/// The call stays anyway: it is still correct per CLAUDE.md ("every path
/// lookup goes through `WorktreeContext`"), and it documents the gate at
/// this call site for a reader who has not read `whereAmI`'s internals —
/// it is just not load-bearing today, since `whereAmI` would throw on its
/// own either way.
private func runWhereAmI(
    workingDirectory: String
) -> (stdout: String, stderr: String, exitCode: ExitCode) {
    do {
        _ = try WorktreeContext.resolve(path: workingDirectory)
        let result = try whereAmI(path: workingDirectory)
        let envelope = Envelope(result: EncodableResult(result))
        return (stdout: encodeJSON(envelope), stderr: "", exitCode: .success)
    } catch {
        let message = String(describing: error)
        let fail = EnvelopeFail(code: .repositoryError, message: message)
        let human = "[error] \(fail.error.code.rawValue): \(fail.error.message)\n"
        return (stdout: encodeJSON(fail), stderr: human, exitCode: .repositoryError)
    }
}

/// `switchyard status` — resolves `WorktreeContext` for the **caller's**
/// working directory first, before calling `gitStatus`. The passed path is
/// the caller's, never `FileManager.default.currentDirectoryPath`, which is
/// the app's.
///
/// `includeIgnored` stays at its default (`false`) — a flag surface is
/// #0010/#0011's, not this issue's.
private func runStatus(
    workingDirectory: String
) -> (stdout: String, stderr: String, exitCode: ExitCode) {
    do {
        _ = try WorktreeContext.resolve(path: workingDirectory)
        let result = try gitStatus(at: workingDirectory)
        let envelope = Envelope(result: EncodableResult(result))
        return (stdout: encodeJSON(envelope), stderr: "", exitCode: .success)
    } catch {
        let message = String(describing: error)
        let fail = EnvelopeFail(code: .repositoryError, message: message)
        let human = "[error] \(fail.error.code.rawValue): \(fail.error.message)\n"
        return (stdout: encodeJSON(fail), stderr: human, exitCode: .repositoryError)
    }
}

/// `switchyard conflicts` — resolves `WorktreeContext` for the **caller's**
/// working directory first, before calling `conflictsSurface`. The passed
/// path is the caller's, never `FileManager.default.currentDirectoryPath`,
/// which is the app's.
///
/// The result is the conflicts surface (#0065): the conflicted paths plus
/// `rerereReplayed` — the paths where a recorded rerere resolution has been
/// replayed into the working file during the live conflict. Reported, never
/// silent: those paths still read as unmerged in the index while their text
/// carries no conflict markers, and the field is the only record of why.
private func runConflicts(
    workingDirectory: String
) -> (stdout: String, stderr: String, exitCode: ExitCode) {
    do {
        _ = try WorktreeContext.resolve(path: workingDirectory)
        let result = try conflictsSurface(at: workingDirectory)
        let envelope = Envelope(result: EncodableResult(result))
        return (stdout: encodeJSON(envelope), stderr: "", exitCode: .success)
    } catch {
        let message = String(describing: error)
        let fail = EnvelopeFail(code: .repositoryError, message: message)
        let human = "[error] \(fail.error.code.rawValue): \(fail.error.message)\n"
        return (stdout: encodeJSON(fail), stderr: human, exitCode: .repositoryError)
    }
}

/// `switchyard wt list` — resolves `WorktreeContext` for the **caller's**
/// working directory first, before calling `worktreeList`. The passed path
/// is the caller's, never `FileManager.default.currentDirectoryPath`, which
/// is the app's. Entry paths may contain newlines; the arm renders JSON
/// only, so porcelain's human-readable form is never involved.
private func runWorktreeList(
    workingDirectory: String
) -> (stdout: String, stderr: String, exitCode: ExitCode) {
    do {
        _ = try WorktreeContext.resolve(path: workingDirectory)
        let result = try worktreeList(path: workingDirectory)
        let envelope = Envelope(result: EncodableResult(result))
        return (stdout: encodeJSON(envelope), stderr: "", exitCode: .success)
    } catch {
        let message = String(describing: error)
        let fail = EnvelopeFail(code: .repositoryError, message: message)
        let human = "[error] \(fail.error.code.rawValue): \(fail.error.message)\n"
        return (stdout: encodeJSON(fail), stderr: human, exitCode: .repositoryError)
    }
}

/// `switchyard wt where` — resolves `WorktreeContext` for the **caller's**
/// working directory first, before calling `yardWhere`. The passed path is
/// the caller's, never `FileManager.default.currentDirectoryPath`, which is
/// the app's. `yardWhere` resolves `WorktreeContext` internally as well (and
/// throws outside a repository on its own), so the explicit call here is the
/// same documentation gate the other engine arms keep, not the only check.
private func runWorktreeWhere(
    workingDirectory: String
) -> (stdout: String, stderr: String, exitCode: ExitCode) {
    do {
        _ = try WorktreeContext.resolve(path: workingDirectory)
        let result = try yardWhere(path: workingDirectory)
        let envelope = Envelope(result: EncodableResult(result))
        return (stdout: encodeJSON(envelope), stderr: "", exitCode: .success)
    } catch {
        let message = String(describing: error)
        let fail = EnvelopeFail(code: .repositoryError, message: message)
        let human = "[error] \(fail.error.code.rawValue): \(fail.error.message)\n"
        return (stdout: encodeJSON(fail), stderr: human, exitCode: .repositoryError)
    }
}

/// `switchyard hunks` — parses the required area flag, then resolves
/// `WorktreeContext` for the **caller's** working directory before calling
/// `listHunks`. The passed path is the caller's, never
/// `FileManager.default.currentDirectoryPath`, which is the app's.
///
/// `area` is required with no default: exactly one of `--staged` or
/// `--unstaged` maps to `DiffArea.staged`/`.unstaged`. A missing,
/// unparseable, or duplicated flag — any argument tail that is not exactly
/// one known area flag — is refused the way `runYard`'s unknown-subcommand
/// path refuses (`EnvelopeFail(code: .usage, …)`, the human-readable line on
/// stderr, exit 1), and the refusal happens before any repository access, so
/// it does not depend on where the command was run. A thrown engine error is
/// a repository failure at exit 6, like every other arm here.
private func runHunks(
    arguments: [String],
    workingDirectory: String
) -> (stdout: String, stderr: String, exitCode: ExitCode) {
    let tail = Array(arguments.dropFirst())
    // `--commit <rev>` (#0716) lists the hunks the commit introduced — the
    // `commitDiff` diff `split` resolves its hunk id against, so the ids
    // printed here are exactly the ids `split <rev> <id>` accepts.
    enum Selector { case area(DiffArea), commit(String) }
    let selector: Selector? = {
        if tail.count == 2, tail[0] == "--commit", !tail[1].hasPrefix("-") {
            return .commit(tail[1])
        }
        guard tail.count == 1 else { return nil }
        switch tail[0] {
        case "--staged": return .area(.staged)
        case "--unstaged": return .area(.unstaged)
        default: return nil
        }
    }()
    guard let selector else {
        let received = tail.isEmpty ? "no area flag" : "'\(tail.joined(separator: " "))'"
        let fail = EnvelopeFail(
            code: .usage,
            message: "hunks requires exactly one of --staged, --unstaged, or --commit <rev>; got \(received).")
        let human = "[error] \(fail.error.code.rawValue): \(fail.error.message)\n"
        return (stdout: encodeJSON(fail), stderr: human, exitCode: .usage)
    }

    do {
        _ = try WorktreeContext.resolve(path: workingDirectory)
        let result: [FileDiff]
        switch selector {
        case let .area(area):
            result = try listHunks(at: workingDirectory, area: area)
        case let .commit(revision):
            // An unknown revision is a failed request (exit 4), not a
            // missing repository: probe it the quiet way first, the shape
            // `Split.run`'s own resolution uses.
            let probe = try GitProcess().capture(
                ["rev-parse", "--verify", "--quiet", "\(revision)^{commit}"],
                workingDirectory: workingDirectory)
            guard probe.exitCode == 0, let oid = probe.lines.first, !oid.isEmpty else {
                let fail = EnvelopeFail(
                    code: .requestFailed,
                    message: "hunks --commit: '\(revision)' does not name a commit.")
                let human = "[error] \(fail.error.code.rawValue): \(fail.error.message)\n"
                return (stdout: encodeJSON(fail), stderr: human, exitCode: .requestFailed)
            }
            result = try commitDiff(at: workingDirectory, revision: oid)
        }
        let envelope = Envelope(result: EncodableResult(result))
        return (stdout: encodeJSON(envelope), stderr: "", exitCode: .success)
    } catch {
        let message = String(describing: error)
        let fail = EnvelopeFail(code: .repositoryError, message: message)
        let human = "[error] \(fail.error.code.rawValue): \(fail.error.message)\n"
        return (stdout: encodeJSON(fail), stderr: human, exitCode: .repositoryError)
    }
}

/// `switchyard log` — refuses any option flag, then resolves
/// `WorktreeContext` for the **caller's** working directory before calling
/// `CommitLog.run`. The passed path is the caller's, never
/// `FileManager.default.currentDirectoryPath`, which is the app's.
///
/// The argument tail is zero or more range arguments (e.g. `main..HEAD`);
/// an empty tail is the engine's own default (explicit `HEAD`).
/// `CommitLogOptions` stays engine-side: there are no option flags on this
/// surface (#0346), so any `-`-prefixed token — anywhere in the tail — is
/// refused the way `runYard`'s unknown-subcommand path refuses
/// (`EnvelopeFail(code: .usage, …)`, the human-readable line on stderr,
/// exit 1). The refusal happens before any repository access, so it does not
/// depend on where the command was run. A thrown engine error is a
/// repository failure at exit 6, like every other arm here.
private func runLog(
    arguments: [String],
    workingDirectory: String
) -> (stdout: String, stderr: String, exitCode: ExitCode) {
    let tail = Array(arguments.dropFirst())
    if let flag = tail.first(where: { $0.hasPrefix("-") }) {
        let fail = EnvelopeFail(
            code: .usage,
            message: "log takes only range arguments (e.g. main..HEAD); got the flag '\(flag)'.")
        let human = "[error] \(fail.error.code.rawValue): \(fail.error.message)\n"
        return (stdout: encodeJSON(fail), stderr: human, exitCode: .usage)
    }

    do {
        _ = try WorktreeContext.resolve(path: workingDirectory)
        let result = try CommitLog.run(path: workingDirectory, rangeArguments: tail)
        let envelope = Envelope(result: EncodableResult(result))
        return (stdout: encodeJSON(envelope), stderr: "", exitCode: .success)
    } catch where tail.isEmpty && headIsUnborn(workingDirectory) {
        // #0718: the default range is `HEAD`, and an unborn branch has no
        // commits — an empty history, not a repository error.
        let envelope = Envelope(result: EncodableResult([CommitLogEntry]()))
        return (stdout: encodeJSON(envelope), stderr: "", exitCode: .success)
    } catch {
        let message = String(describing: error)
        let fail = EnvelopeFail(code: .repositoryError, message: message)
        let human = "[error] \(fail.error.code.rawValue): \(fail.error.message)\n"
        return (stdout: encodeJSON(fail), stderr: human, exitCode: .repositoryError)
    }
}

/// `switchyard graph` — parses the optional limit flag, then resolves
/// `WorktreeContext` for the **caller's** working directory before calling
/// `graphRows`. The passed path is the caller's, never
/// `FileManager.default.currentDirectoryPath`, which is the app's.
///
/// The argument grammar is strict: the only accepted tails are `[]` and
/// `["--limit", "<positive int>"]`. The value must be bare ASCII digits —
/// `Int("+3")` and `Int("-1")` both parse, and a sign, whitespace, or a
/// decimal point is refused before `Int` ever sees it; zero and a digit run
/// too long for `Int` are refused too. The joined form
/// `--limit=3` is refused: one token, not the flag-then-value shape this
/// surface accepts. A duplicated flag, a missing value, or any other token
/// (e.g. `--all` — the app's graph view grows its own revision surface, not
/// this command, #0347) is refused the way `runYard`'s unknown-subcommand
/// path refuses (`EnvelopeFail(code: .usage, …)`, the human-readable line on
/// stderr, exit 1). The refusal happens before any repository access, so it
/// does not depend on where the command was run. `revisions` stays at the
/// engine's default `["HEAD"]`. A thrown engine error is a repository
/// failure at exit 6, like every other arm here.
private func runGraph(
    arguments: [String],
    workingDirectory: String
) -> (stdout: String, stderr: String, exitCode: ExitCode) {
    let tail = Array(arguments.dropFirst())
    var limit: Int?
    var usageMessage: String?
    switch tail.count {
    case 0:
        break
    case 2 where tail[0] == "--limit":
        let value = tail[1]
        if !value.isEmpty,
           value.allSatisfy({ ("0"..."9").contains($0) }),
           let parsed = Int(value), parsed > 0 {
            limit = parsed
        } else {
            usageMessage = "graph's --limit takes a positive integer value; got '\(value)'."
        }
    default:
        usageMessage = "graph takes at most one optional --limit <n> flag; got '\(tail.joined(separator: " "))'."
    }
    if let usageMessage {
        let fail = EnvelopeFail(code: .usage, message: usageMessage)
        let human = "[error] \(fail.error.code.rawValue): \(fail.error.message)\n"
        return (stdout: encodeJSON(fail), stderr: human, exitCode: .usage)
    }

    do {
        _ = try WorktreeContext.resolve(path: workingDirectory)
        let result = try graphRows(at: workingDirectory, limit: limit)
        let envelope = Envelope(result: EncodableResult(result))
        return (stdout: encodeJSON(envelope), stderr: "", exitCode: .success)
    } catch where headIsUnborn(workingDirectory) {
        // #0718: `graph` always starts from `HEAD`, and an unborn branch has
        // no commits — an empty graph, not a repository error.
        let envelope = Envelope(result: EncodableResult([GraphRow]()))
        return (stdout: encodeJSON(envelope), stderr: "", exitCode: .success)
    } catch {
        let message = String(describing: error)
        let fail = EnvelopeFail(code: .repositoryError, message: message)
        let human = "[error] \(fail.error.code.rawValue): \(fail.error.message)\n"
        return (stdout: encodeJSON(fail), stderr: human, exitCode: .repositoryError)
    }
}

/// `switchyard verify` — parses the required revision argument, then resolves
/// `WorktreeContext` for the **caller's** working directory before calling
/// `SignatureVerification.run`. The passed path is the caller's, never
/// `FileManager.default.currentDirectoryPath`, which is the app's.
///
/// Exactly one revision argument is accepted (e.g. `HEAD`): an empty tail,
/// two or more tokens, or any `-`-prefixed token is refused the way
/// `runYard`'s unknown-subcommand path refuses (`EnvelopeFail(code: .usage,
/// …)`, the human-readable line on stderr, exit 1). The refusal happens
/// before any repository access, so it does not depend on where the command
/// was run.
///
/// The exit code reports whether the command ran, not what the verdict was:
/// a commit with a bad or missing signature is a successful command whose
/// `SignatureVerification` payload says so. The engine throws only on
/// repository/transport failure, which maps to `repository_error` at exit 6,
/// like every other arm here. `extraEnvironment` stays empty from the CLI —
/// tests may use it, the production surface does not.
private func runVerify(
    arguments: [String],
    workingDirectory: String
) -> (stdout: String, stderr: String, exitCode: ExitCode) {
    let tail = Array(arguments.dropFirst())
    guard tail.count == 1, !tail[0].hasPrefix("-") else {
        let received = tail.isEmpty ? "no revision" : "'\(tail.joined(separator: " "))'"
        let fail = EnvelopeFail(
            code: .usage,
            message: "verify requires exactly one revision argument (e.g. HEAD); got \(received).")
        let human = "[error] \(fail.error.code.rawValue): \(fail.error.message)\n"
        return (stdout: encodeJSON(fail), stderr: human, exitCode: .usage)
    }
    let revision = tail[0]

    do {
        _ = try WorktreeContext.resolve(path: workingDirectory)
        let result = try SignatureVerification.run(revision: revision, in: workingDirectory)
        let envelope = Envelope(result: EncodableResult(result))
        return (stdout: encodeJSON(envelope), stderr: "", exitCode: .success)
    } catch {
        let message = String(describing: error)
        let fail = EnvelopeFail(code: .repositoryError, message: message)
        let human = "[error] \(fail.error.code.rawValue): \(fail.error.message)\n"
        return (stdout: encodeJSON(fail), stderr: human, exitCode: .repositoryError)
    }
}

/// True when the repository at `workingDirectory` is on an unborn branch:
/// `HEAD` is a symbolic ref to a branch that has no commit yet (#0718).
/// Asked only after `log` or `graph` has already failed, so a repository
/// with commits pays no extra git call. A detached or committed `HEAD`, a
/// path outside any repository, and a git that cannot be launched all
/// answer false, so those failures keep their repository error.
func headIsUnborn(_ workingDirectory: String, git: GitProcess = GitProcess()) -> Bool {
    guard let symbolic = try? git.capture(["symbolic-ref", "-q", "HEAD"],
                                          workingDirectory: workingDirectory),
          symbolic.exitCode == 0,
          let resolved = try? git.capture(["rev-parse", "--verify", "-q", "HEAD"],
                                          workingDirectory: workingDirectory)
    else { return false }
    return resolved.exitCode != 0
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
