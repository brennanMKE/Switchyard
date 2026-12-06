// WhereAmI.swift

import Foundation

/// The output of `yard whereami`. One call returns every field; no
/// follow-up command is required.
public struct WhereAmI: Sendable, Equatable {

    /// The branch name, e.g. `"main"`. Nil when HEAD is detached.
    public let branch: String?

    /// The upstream ref, e.g. `"origin/main"`. Nil when none is set or on a
    /// detached HEAD.
    public let upstream: String?

    /// Number of commits ahead of the upstream. Nil when there is no
    /// upstream to compare against.
    public let ahead: Int?

    /// Number of commits behind the upstream. Nil when there is no upstream
    /// to compare against.
    public let behind: Int?

    /// True when a rebase is in progress. Tests this via `git rev-parse
    /// --git-path` for both rebase state directories so it is correct in a
    /// linked worktree and on a reftable repository.
    public let isMidRebase: Bool

    /// True when a merge is in progress.
    public let isMidMerge: Bool

    /// True when a cherry-pick is in progress: `CHERRY_PICK_HEAD` resolves,
    /// tested via `git rev-parse --verify -q` in both ref formats (#0724).
    public let isMidCherryPick: Bool

    /// True when a revert is in progress: `REVERT_HEAD` resolves. Tested via
    /// `git rev-parse --verify -q` so it is correct in a linked worktree and
    /// on a reftable repository, where the pseudo-ref is no file (#0724).
    public let isMidRevert: Bool

    /// Number of stash entries, as returned by `git stash list`.
    public let stashCount: Int

    /// Number of untracked entries in the worktree, as `gitStatus` lists
    /// them: `git ls-files --others --exclude-standard --directory
    /// --no-empty-directory -z`, run at the worktree's top level so the
    /// count is the same from any directory, with a wholly untracked
    /// directory counted once (#0710).
    public let untrackedCount: Int

    /// Number of files differing between the index and the working tree, as
    /// returned by `git diff --name-only -z`. A file that is staged and left
    /// otherwise untouched is **not** counted here — see the probe at
    /// `WhereAmI.swift:250-278` for the measurements that pin this against
    /// `git diff-index HEAD`, which counted it wrongly (#0262).
    public let unstagedCount: Int

    /// Number of files with staged changes, as returned by
    /// `git diff-index -M --ita-invisible-in-index --name-only -z --cached
    /// HEAD`: one NUL-terminated path per staged entry, so a staged rename
    /// counts once (#0711) and an intent-to-add file not at all — the
    /// count of `gitStatus` entries whose `staged` is not `.`.
    public let stagedCount: Int

    /// True when the index contains unmerged (conflicted) entries. Derived from
    /// `conflictCount`.
    public let hasConflicts: Bool

    /// Number of paths with unmerged entries in the index — one per conflicted
    /// file, regardless of how many stage entries it has. Backed by
    /// `git diff --name-only -z --diff-filter=U`; `-z` because the non-`-z`
    /// form quotes paths containing special characters, and this project
    /// counts NUL-terminated fields everywhere else for the same reason.
    public let conflictCount: Int

    /// The short form of HEAD's object id, e.g. `"a1b2c3d"`.
    public let headOID: String

    /// The raw form of HEAD, for debugging. Always a SHA or empty (the code
    /// runs `git rev-parse HEAD`), never the symbolic `"ref: refs/heads/main"`
    /// form. Empty on a fresh repository with no commits yet.
    public let rawHead: String

    public init(
        branch: String?,
        upstream: String?,
        ahead: Int?,
        behind: Int?,
        isMidRebase: Bool,
        isMidMerge: Bool,
        isMidCherryPick: Bool,
        isMidRevert: Bool,
        stashCount: Int,
        untrackedCount: Int,
        unstagedCount: Int,
        stagedCount: Int,
        hasConflicts: Bool,
        conflictCount: Int,
        headOID: String,
        rawHead: String
    ) {
        self.branch = branch
        self.upstream = upstream
        self.ahead = ahead
        self.behind = behind
        self.isMidRebase = isMidRebase
        self.isMidMerge = isMidMerge
        self.isMidCherryPick = isMidCherryPick
        self.isMidRevert = isMidRevert
        self.stashCount = stashCount
        self.untrackedCount = untrackedCount
        self.unstagedCount = unstagedCount
        self.stagedCount = stagedCount
        self.hasConflicts = hasConflicts
        self.conflictCount = conflictCount
        self.headOID = headOID
        self.rawHead = rawHead
    }
}

// MARK: - Wire encoding (#0129)

/// `WhereAmI` is a `schemaVersion: 1` payload: it encodes through `YardKit`'s
/// `Envelope` via `EncodableResult`, which requires `Encodable & Sendable`.
/// The conformance lives here, in the engine, as plain-stdlib `Encodable` —
/// the engine still imports nothing (the arrow `YardKit -/-> YardGit` is
/// asserted by `LayeringTests` in both directions).
extension WhereAmI: Encodable {
    /// The stable wire keys. Identical to the member names on purpose: the
    /// enum exists so a member rename becomes a compile error here instead of
    /// a silent wire change. No case carries a raw value — the case name IS
    /// the wire key, and `WhereAmIWireTests` pins the encoded bytes.
    private enum CodingKeys: String, CodingKey {
        case branch, upstream, ahead, behind
        case isMidRebase, isMidMerge, isMidCherryPick, isMidRevert
        case stashCount, untrackedCount, unstagedCount, stagedCount
        case hasConflicts, conflictCount, headOID, rawHead
    }
}

/// Resolves every piece of "where am I" state for a repository rooted at `path`.
///
/// Shells out to `git` for each field, using `WorktreeContext` and the
/// `path(for:)` helper to find state files in a way that is correct for
/// linked worktrees and reftable repositories.
///
/// - Throws: `WorktreeContext.Error.notARepository` when `path` is not inside
///   a git repository (or when git cannot answer `rev-parse` there at all).
///   An empty-but-real repository does not throw: `git init` with no commits
///   returns the legitimate empty state (`branch: "main"`, `headOID: ""`).
public func whereAmI(
    path: String,
    git: GitProcess = GitProcess()
) throws -> WhereAmI {

    // The not-a-repository gate (#0140, guide §9 M1 criterion 3). Without it
    // every probe below degrades to nil/0/"" on a non-repository and the
    // function returns the forbidden success-value-with-empty-fields shape.
    // Resolving `WorktreeContext` first is also what CLAUDE.md requires — it
    // is resolved once per invocation. Only the untracked probe reads it
    // (its top level, #0710); every other probe goes through `git -C path`
    // and `rev-parse --git-path`, which is worktree- and reftable-correct.
    let context = try WorktreeContext.resolve(path: path, git: git)

    // HEAD's raw form: a full SHA or empty. An empty repository has no HEAD
    // yet, so fall back to ""; callers can still check the branch via
    // `symbolic-ref -q`, whose exit code is checked below.
    let rawHead: String = {
        guard let out = try? git.run(
            ["rev-parse", "HEAD"], workingDirectory: path) else { return "" }
        let text = out.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text != "HEAD" else { return "" }
        return text
    }()

    // Branch: the short ref name if HEAD points at a branch, nil on detached.
    let branch = try git.capture(
        ["symbolic-ref", "-q", "--short", "HEAD"], workingDirectory: path
    )
    let branchName: String? = {
        guard branch.exitCode == 0, !branch.text.isEmpty else { return nil }
        return branch.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }()

    // Upstream via the reflog entry `@{upstream}`. Only resolved when we are
    // on a branch; detached HEADs have no upstream by convention.
    var upstream: String? = nil
    var ahead: Int? = nil
    var behind: Int? = nil
    if branchName != nil {
        let upstreamOut = try git.capture(
            ["rev-parse", "--abbrev-ref", "@{upstream}"], workingDirectory: path
        )
        if upstreamOut.exitCode == 0, !upstreamOut.text.isEmpty {
            upstream = upstreamOut.text.trimmingCharacters(in: .whitespacesAndNewlines)

            // ahead/behind via merge-base against the upstream.
            let abOut = try git.capture(
                ["rev-list", "--left-right", "--count", "HEAD...@{upstream}"],
                workingDirectory: path
            )
            if abOut.exitCode == 0, let firstTwo = abOut.lines.prefix(2).first {
                // Output is "<ahead> <behind>\n", but the first line may
                // contain both numbers on separated lines, so split by any
                // whitespace and grab two ints.
                let parts = firstTwo.split(omittingEmptySubsequences: true) { $0.isWhitespace }
                if parts.count >= 2,
                   let a = Int(parts[0]), let b = Int(parts[1]) {
                    ahead = a; behind = b
                }
            }
        }
    }

    // Rebase / merge / cherry-pick / revert state. Use `git rev-parse --git-path`
    // so this is correct in a linked worktree (where state lives under
    // $GIT_DIR) and on reftable repositories (where refs/ does not exist).
    let isMidRebase = {
        for name in ["rebase-merge", "rebase-apply"] {
            guard let p = try? git.run(
                ["rev-parse", "--path-format=absolute", "--git-path", name],
                workingDirectory: path
            ), let dir = p.lines.first, !dir.isEmpty else { continue }
            if FileManager.default.fileExists(atPath: dir) { return true }
        }
        return false
    }()

    let mergePath: Bool = {
        guard let out = try? git.run(
            ["rev-parse", "--path-format=absolute", "--git-path", "MERGE_HEAD"],
            workingDirectory: path), let p = out.lines.first, !p.isEmpty else { return false }
        return FileManager.default.fileExists(atPath: p)
    }()

    // CHERRY_PICK_HEAD and REVERT_HEAD are pseudo-refs. Under the reftable
    // format git 2.54.0 stores them in the ref table, not as files, so a
    // `--git-path` + `fileExists` probe is always false there (#0724).
    // `rev-parse --verify -q` resolves them in both formats: exit 0 while the
    // operation is in progress, 1 otherwise.
    let cherryPath: Bool = (try? git.capture(
        pseudoRefVerifyArguments("CHERRY_PICK_HEAD"), workingDirectory: path
    ).exitCode) == 0

    let revertPath: Bool = (try? git.capture(
        pseudoRefVerifyArguments("REVERT_HEAD"), workingDirectory: path
    ).exitCode) == 0

    // Stash count via `git stash list`. Each line is one entry. Empty output
    // (or a non-zero exit on an old git without stash) means zero. This does
    // not read state files directly, so it is correct in a linked worktree.
    let stashCount: Int = {
        guard let out = try? git.capture(["stash", "list"], workingDirectory: path),
              out.exitCode == 0 else { return 0 }
        let text = out.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? 0 : text.split(separator: "\n").count
    }()

    // Untracked (#0710): `ls-files` lists only what lies under its working
    // directory, file by file, so run from `sub/dir` the old probe counted
    // that directory's files alone. Run at the top level with `--directory
    // --no-empty-directory` it lists exactly the `?` entries `gitStatus`
    // reports — measured 2026-12-05, git 2.54.0, from `sub/dir` of a
    // worktree holding untracked root files, `sub/dir/q.txt`, `deep/a/b/d.txt`,
    // a nested repository, a directory of empty directories and one holding
    // only an ignored file: both print `.gitignore deep/ mixed/ nested/ sub/
    // tracked/new-untracked.txt untracked.txt with space.txt ünï.txt`.
    // `-z` keeps a path holding a newline one entry. A bare repository has no
    // top level and no worktree; `ls-files` fails there and the count is 0.
    let untrackedCount: Int = {
        guard let out = try? git.capture(
            untrackedCountArguments, workingDirectory: context.topLevel ?? path),
              out.exitCode == 0 else { return 0 }
        return countNULSeparatedPaths(out.standardOutput, deduplicated: false)
    }()

    // Unstaged: `git diff-index HEAD` compares HEAD to the working tree, so a
    // file that is staged and then left alone still shows up as "changed"
    // there — measured, git 2.50.1: one file staged via `git add` with the
    // working tree otherwise matching the index gives `git diff --name-only`
    // empty output but `git diff-index --name-status HEAD` reports `M`. The
    // correct probe for index-vs-working-tree is `git diff --name-only`
    // (equivalently `git diff-files`, measured identical here, including for
    // a file deleted from the working tree and a mode-only change — both
    // detect the deletion because the path simply does not exist to stat).
    // `-z` is used, matching `conflictCount` below, because the non-`-z` form
    // quotes paths with special characters. Fields are deduplicated through a
    // `Set` rather than simply counted: measured against a repository with an
    // unmerged (conflicted) path, plain `git diff --name-only -z` (no
    // `--diff-filter`) lists that path *twice* — once against each side of
    // the conflict — where `git diff-index HEAD` and `conflictCount`'s
    // `--diff-filter=U` each list it once. Without the dedup, a conflicted
    // repository would overcount unstagedCount by one per conflicted path.
    let unstagedCount: Int = {
        guard let out = try? git.capture(
            ["diff", "--name-only", "-z"], workingDirectory: path),
              out.exitCode == 0 else { return 0 }
        // Deduplicated: a conflicted path is listed once per side by plain
        // `git diff` without `--diff-filter` (see the conflict probe below),
        // and must not be double-counted here.
        return countNULSeparatedPaths(out.standardOutput, deduplicated: true)
    }()

    // Staged: `diff-index --cached HEAD` lists entries with staged changes.
    // `-M` (#0711): `diff-index` is plumbing and never reads `diff.renames`,
    // so without it a staged rename is two entries — measured 2026-12-05,
    // git 2.54.0, after `git mv b-renamed.txt b3.txt`: plain `diff-index
    // --name-status --cached HEAD` prints `D b-renamed.txt` and `A b3.txt`,
    // with `-M` one `R100 b-renamed.txt b3.txt`, matching `gitStatus`'s one
    // `2 R.` record. `--ita-invisible-in-index`: an intent-to-add file is
    // `.A` in `git status` (nothing staged) but `diff-index --cached` lists
    // it unless told not to (measured, same git). `--name-only -z` prints
    // the new path once per entry, NUL-terminated, so a path with a newline
    // is one entry too.
    let stagedCount: Int = {
        guard let out = try? git.capture(
            stagedCountArguments, workingDirectory: path),
              out.exitCode == 0 else { return 0 }
        return countNULSeparatedPaths(out.standardOutput, deduplicated: false)
    }()

    // Conflicts: `diff --name-only -z --diff-filter=U` lists each conflicted
    // path exactly once, NUL-terminated. We count the NULs to get a true
    // path-count rather than a stage-entry count. `ls-files -u` lists up to
    // three entries per path and is not suitable for counting. The `git diff`
    // form still lists a path whose worktree content happens to match a stage,
    // so it does not silently drop a hand-edited conflict.
    let conflictCount: Int = {
        guard let out = try? git.capture(
            ["diff", "--name-only", "-z", "--diff-filter=U"], workingDirectory: path),
              out.exitCode == 0 else { return 0 }
        return countNULSeparatedPaths(out.standardOutput, deduplicated: false)
    }()

    let hasConflicts: Bool = conflictCount > 0

    let shortOID = {
        // `git rev-parse --short HEAD` returns a short hash and canonicalizes.
        guard let out = try? git.run(
            ["rev-parse", "--short=7", "HEAD"], workingDirectory: path),
              let line = out.lines.first, !line.isEmpty else { return "" }
        return line
    }()

    return WhereAmI(
        branch: branchName,
        upstream: upstream,
        ahead: ahead,
        behind: behind,
        isMidRebase: isMidRebase,
        isMidMerge: mergePath,
        isMidCherryPick: cherryPath,
        isMidRevert: revertPath,
        stashCount: stashCount,
        untrackedCount: untrackedCount,
        unstagedCount: unstagedCount,
        stagedCount: stagedCount,
        hasConflicts: hasConflicts,
        conflictCount: conflictCount,
        headOID: shortOID,
        rawHead: rawHead
    )
}

/// The `stagedCount` probe, shared by the synchronous and async `whereAmI`
/// so the two cannot drift (#0711). See the synchronous probe for why each
/// flag is there.
private let stagedCountArguments = [
    "diff-index", "-M", "--ita-invisible-in-index", "--name-only", "-z", "--cached", "HEAD",
]

/// Counts NUL-separated paths in `--name-only -z` output: strips the trailing
/// NUL git appends, then counts the fields, deduplicating when asked (a
/// conflicted path is listed once per side by plain `git diff` without
/// `--diff-filter`, and `unstagedCount` must not double-count it). Shared by
/// the synchronous and async `whereAmI` probes (#0344).
private func countNULSeparatedPaths(_ bytes: Data, deduplicated: Bool) -> Int {
    guard !bytes.isEmpty else { return 0 }
    // Strip the trailing NUL that `--name-only -z` appends.
    let trimmed = bytes.dropLast(1)
    guard !trimmed.isEmpty else { return 0 }
    let fields = trimmed.split(whereSeparator: { $0 == 0 })
    return deduplicated ? Set(fields).count : fields.count
}

/// Async twin of `whereAmI(path:git:)` (#0344), for callers already on Swift
/// concurrency's cooperative pool: every probe's `git` subprocess is awaited
/// on the non-blocking `GitProcess` path, so the pool thread is released
/// while git runs instead of being held for the whole call. This is the
/// loader-facing path (#0344) — a repository load runs a dozen probes, and
/// the synchronous version held a pool thread through all of them.
///
/// Keep this body probe-for-probe identical to the synchronous version above
/// — same commands, same order, same fallbacks. The equivalence test
/// `whereAmIAsyncMatchesSync` (GitProcessAsyncTests) pins the two against the
/// same fixture repository.
public func whereAmI(
    path: String,
    git: GitProcess = GitProcess()
) async throws -> WhereAmI {
    // The not-a-repository gate, same as the synchronous version: without it
    // every probe below degrades to nil/0/"" on a non-repository.
    let context = try await WorktreeContext.resolve(path: path, git: git)

    // HEAD's raw form: a full SHA or empty.
    var rawHead = ""
    if let out = try? await git.run(["rev-parse", "HEAD"], workingDirectory: path) {
        let text = out.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty, text != "HEAD" { rawHead = text }
    }

    // Branch: the short ref name if HEAD points at a branch, nil on detached.
    let branch = try await git.capture(
        ["symbolic-ref", "-q", "--short", "HEAD"], workingDirectory: path
    )
    var branchName: String?
    if branch.exitCode == 0, !branch.text.isEmpty {
        branchName = branch.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // Upstream via the reflog entry `@{upstream}`, with ahead/behind against
    // it — only resolved on a branch, same as the synchronous version.
    var upstream: String?
    var ahead: Int?
    var behind: Int?
    if branchName != nil {
        let upstreamOut = try await git.capture(
            ["rev-parse", "--abbrev-ref", "@{upstream}"], workingDirectory: path
        )
        if upstreamOut.exitCode == 0, !upstreamOut.text.isEmpty {
            upstream = upstreamOut.text.trimmingCharacters(in: .whitespacesAndNewlines)

            let abOut = try await git.capture(
                ["rev-list", "--left-right", "--count", "HEAD...@{upstream}"],
                workingDirectory: path
            )
            if abOut.exitCode == 0, let firstTwo = abOut.lines.prefix(2).first {
                let parts = firstTwo.split(omittingEmptySubsequences: true) { $0.isWhitespace }
                if parts.count >= 2,
                   let a = Int(parts[0]), let b = Int(parts[1]) {
                    ahead = a; behind = b
                }
            }
        }
    }

    // Rebase / merge / cherry-pick / revert state via `git rev-parse --git-path`, so
    // this is correct in a linked worktree and on reftable repositories.
    var isMidRebase = false
    for name in ["rebase-merge", "rebase-apply"] {
        guard let p = try? await git.run(
            ["rev-parse", "--path-format=absolute", "--git-path", name],
            workingDirectory: path
        ), let dir = p.lines.first, !dir.isEmpty else { continue }
        if FileManager.default.fileExists(atPath: dir) {
            isMidRebase = true
            break
        }
    }

    var mergePath = false
    if let out = try? await git.run(
        ["rev-parse", "--path-format=absolute", "--git-path", "MERGE_HEAD"],
        workingDirectory: path), let p = out.lines.first, !p.isEmpty {
        mergePath = FileManager.default.fileExists(atPath: p)
    }

    // Pseudo-refs, resolved in both ref formats — see the synchronous
    // version (#0724).
    let cherryPath = (try? await git.capture(
        pseudoRefVerifyArguments("CHERRY_PICK_HEAD"), workingDirectory: path
    ).exitCode) == 0

    let revertPath = (try? await git.capture(
        pseudoRefVerifyArguments("REVERT_HEAD"), workingDirectory: path
    ).exitCode) == 0

    // Stash count via `git stash list`; empty output (or a non-zero exit on
    // an old git without stash) means zero.
    var stashCount = 0
    if let out = try? await git.capture(["stash", "list"], workingDirectory: path),
       out.exitCode == 0 {
        let text = out.text.trimmingCharacters(in: .whitespacesAndNewlines)
        stashCount = text.isEmpty ? 0 : text.split(separator: "\n").count
    }

    // Untracked: at the top level, directories collapsed — see the
    // synchronous version (#0710).
    var untrackedCount = 0
    if let out = try? await git.capture(
        untrackedCountArguments, workingDirectory: context.topLevel ?? path),
        out.exitCode == 0 {
        untrackedCount = countNULSeparatedPaths(out.standardOutput, deduplicated: false)
    }

    // Unstaged: `git diff --name-only -z` (index vs working tree), NUL-
    // separated, deduplicated — see the synchronous version for why.
    var unstagedCount = 0
    if let out = try? await git.capture(
        ["diff", "--name-only", "-z"], workingDirectory: path),
        out.exitCode == 0 {
        unstagedCount = countNULSeparatedPaths(out.standardOutput, deduplicated: true)
    }

    // Staged: `diff-index -M --cached HEAD` — see the synchronous version.
    var stagedCount = 0
    if let out = try? await git.capture(
        stagedCountArguments, workingDirectory: path),
        out.exitCode == 0 {
        stagedCount = countNULSeparatedPaths(out.standardOutput, deduplicated: false)
    }

    // Conflicts: `diff --name-only -z --diff-filter=U`, one NUL-terminated
    // path per conflict — see the synchronous version for why this form.
    var conflictCount = 0
    if let out = try? await git.capture(
        ["diff", "--name-only", "-z", "--diff-filter=U"], workingDirectory: path),
        out.exitCode == 0 {
        conflictCount = countNULSeparatedPaths(out.standardOutput, deduplicated: false)
    }

    // `git rev-parse --short=7 HEAD` returns a short hash and canonicalizes.
    var shortOID = ""
    if let out = try? await git.run(
        ["rev-parse", "--short=7", "HEAD"], workingDirectory: path),
        let line = out.lines.first, !line.isEmpty {
        shortOID = line
    }

    return WhereAmI(
        branch: branchName,
        upstream: upstream,
        ahead: ahead,
        behind: behind,
        isMidRebase: isMidRebase,
        isMidMerge: mergePath,
        isMidCherryPick: cherryPath,
        isMidRevert: revertPath,
        stashCount: stashCount,
        untrackedCount: untrackedCount,
        unstagedCount: unstagedCount,
        stagedCount: stagedCount,
        hasConflicts: conflictCount > 0,
        conflictCount: conflictCount,
        headOID: shortOID,
        rawHead: rawHead
    )
}

/// The `untrackedCount` probe, shared by the synchronous and async
/// `whereAmI` and run at the worktree's top level (#0710). See the
/// synchronous probe for the measurement.
private let untrackedCountArguments = [
    "ls-files", "--others", "--exclude-standard", "--directory", "--no-empty-directory", "-z",
]

/// The probe for an in-progress pseudo-ref such as `CHERRY_PICK_HEAD`,
/// shared by the synchronous and async `whereAmI` (#0724). Exit 0 means the
/// pseudo-ref resolves; `-q` keeps a missing one silent with exit 1. Measured
/// on git 2.54.0 against a conflicted cherry-pick and a conflicted revert in
/// both `--ref-format=files` and `--ref-format=reftable`: the verify exit is
/// right in all four, while the `--git-path` file exists only under files.
private func pseudoRefVerifyArguments(_ name: String) -> [String] {
    ["rev-parse", "--verify", "-q", name]
}
