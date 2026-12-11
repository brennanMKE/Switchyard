---
name: switchyard
description: Drive the Switchyard git client from the shell with the `switchyard` CLI. Read repository state as JSON with `--json` on every call (whereami, status, log, graph, hunks, conflicts), stage and commit (stage, unstage, commit, discard, stash), switch branches (switch), read a file's history and blame (file-history, blame), sync with and manage remotes (fetch, pull, push, remote), rewrite local history without an editor (reword, drop, reorder, split, absorb, rebase-onto), undo any of it (undo, redo), and hand decisions to the human in the Switchyard app (review, ask, resolve). Use in a git repository on a Mac with Switchyard.app installed, instead of raw git for these operations.
---

# switchyard

`switchyard` is the command-line companion to Switchyard.app, a macOS git client. The app owns the repository engine; the CLI sends each command to it and prints the reply. Every rewrite it performs is recorded in the app's journal, so the human can undo it from the app. `switchyard skill` prints this document.

## Before you start

- Run commands from inside the repository's working tree: the repository is the one containing the current directory. Outside a repository, commands exit 6.
- Most commands launch Switchyard.app if it is not running. `review`, `ask`, `resolve` and `watch` never launch it: they need a human already at the app, and exit 3 without one. Treat exit 3 from those as "no human available" — do not proceed as if approved.
- **Pass `--json` on every call.** Without it, output is plain text for a person at a terminal and its wording may change. With it, a command's stdout is exactly one JSON envelope. The exceptions are `--help`, `--version` and `switchyard skill`, which print text, and `watch`, which streams one JSON object per line. Parse `ok` and the exit code; do not scrape stderr.
- Nothing is interactive. No editor or pager ever opens; messages are passed as flags.
- Every command that changes the repository writes one journal entry first. `switchyard undo` reverses the last one and `switchyard redo` puts it back; the human's Edit ▸ Undo walks the same journal. Undo stops at a push, and at a remote rename or removal, because neither can be taken back by restoring refs.
- Each journal entry records which agent ran the command, and the app's Undo list shows it. Pass `--agent <name>` on any command (letters, digits, `-`, `_`, `.`), or set `SWITCHYARD_AGENT` once; under Claude Code (`CLAUDECODE=1`) the name defaults to `claude-code`.
- Paths are repository-relative, exactly as `status` and `hunks` print them, whatever the current directory.

## Workflows

### Orient yourself

```sh
switchyard whereami --json
switchyard status --json
switchyard log --json main..HEAD
```

`whereami` answers branch, upstream, ahead/behind, and whether a rebase, merge, cherry-pick or revert is in progress, in one call. Check `isMidRebase`, `isMidMerge` and `hasConflicts` before starting any rewrite.

### Stage and commit

```sh
switchyard hunks --json --unstaged
switchyard stage --json src/parser.swift
switchyard stage --json --hunk 3f2a9c1d0b4e
switchyard commit --json --message "Parse trailers"
```

Stage whole files by path, or single hunks by the `id` that `hunks` prints; an id goes stale when the file changes, so list again rather than reusing an old one. `commit --amend` without `--message` keeps `HEAD`'s message, and is refused once `HEAD` has been pushed. `discard` throws away unstaged changes without asking; `undo` brings them back.

### Undo a mistake

```sh
switchyard undo --json
switchyard undo --json --steps 3
switchyard redo --json
```

Each step in the reply names the operation it undid. A walk longer than the journal, or one that would cross a push, is refused whole with exit 6 and changes nothing.

### Switch branches

```sh
switchyard switch --json feature
switchyard switch --json --track origin/feature
switchyard switch --json --detach v1.2
```

`switch` never discards local changes. A change the switch would overwrite refuses the whole switch with exit 6, naming the files, and nothing is touched: commit them, or `stash push` them, then switch. `undo` switches back.

### Read a file's history

```sh
switchyard file-history --json src/parser.swift
switchyard blame --json src/parser.swift --lines 40,60
switchyard blame --json src/parser.swift --revision HEAD~3
```

`file-history` follows renames; each commit's `status` says what it did to the file. `blame` without `--revision` reads the working tree, and a line not yet committed has the all-zero oid. Pass `--lines` on a large file: it bounds git's work, not just the output.

### Manage remotes

```sh
switchyard remote --json list
switchyard remote --json add upstream https://example.com/project.git
switchyard fetch --json upstream
switchyard remote --json prune origin
```

`remote add` and `remote set-url` change configuration only: they are not journaled, and `undo` does not reverse them. `remote rename` and `remote remove` report `undoable: false` — a later `undo` refuses to cross them (exit 6). `fetch <remote>` and `remote prune` are undoable.

### Clean up a branch before review

```sh
switchyard reword --json HEAD~2 --message "Explain the parser change"
switchyard drop --json HEAD~1
switchyard reorder --json HEAD --before HEAD~2
switchyard hunks --json --commit HEAD~1
switchyard split --json HEAD~1 <hunk-id> --first "Add the parser" --second "Use it"
switchyard absorb --json --dry-run
```

Each rewrite is recorded in the app's journal, so the human can undo it. `reword`, `drop`, `reorder`, `rebase-onto`, `split`, `absorb` and `commit --amend` return the journal entry as `entryID`; `switchyard rewrite-diff <entryID>` then shows what the rewrite changed, commit by commit. `absorb --dry-run` reports where staged hunks would go without touching anything; run it before `absorb`.

### When a command exits 8

Exit 8 (`blocked_on_conflicts`) means the operation stopped with conflicts and is left in progress — or, when the message says `refused: the index already holds conflicts`, that an earlier operation's conflicts were already there and nothing was touched; the message names that operation. Do not start another rewrite. Either list them and resolve the files yourself:

```sh
switchyard conflicts --json
```

or hand them to the human and wait:

```sh
switchyard resolve --json --wait --timeout 1800
```

### Ask the human instead of guessing

```sh
switchyard review --json --staged --wait
switchyard ask --json "Squash the fixups before pushing?" --options yes,no
```

`review` exits 0 on approve or amend and 7 on reject; `ask` exits 0 with the chosen option (`optionIndex`, `optionText`) and 7 when the human declines. Both exit 10 when `--timeout` expires, which is neither a yes nor a no.

<!-- BEGIN GENERATED from CommandRegistry.all — edit YardKit/Sources/YardKit/CommandRegistry.swift, then run scripts/generate-skill.sh -->

## Command reference

Pass `--json` (anywhere on the line) on every call: with it, every command prints one JSON envelope on stdout: `{"schemaVersion":1,"ok":true,"result":…}` on success, `{"schemaVersion":1,"ok":false,"error":{"code":…,"message":…,"hint":…}}` on failure. Without `--json` the output is plain text for people, and errors are `error:`/`hint:` lines on stderr. `switchyard schema` prints the full JSON Schema for every command.

### `switchyard`

switchyard CLI — version, help, and command schema.

Usage: `switchyard [--help | --version | [--json] [--agent <name>] <command> [<arguments>]]`

| Flag | Meaning |
|---|---|
| `--agent <name>` | Global: the agent running this command, recorded in the journal entry it writes. Defaults to $SWITCHYARD_AGENT, else claude-code when CLAUDECODE=1. |
| `-h, --help` | Show this help text and exit. |
| `--json` | Global: print the JSON envelope instead of plain text. Agents: pass it on every call. |
| `-v, --version` | Print the CLI version and exit. |

| Exit | Meaning |
|---|---|
| 0 | Help or version text was printed. |
| 1 | Invalid arguments or unknown subcommand. |

### `switchyard noop`

A no-op command that returns a success envelope.

Usage: `switchyard noop [--help]`

| Flag | Meaning |
|---|---|
| `-h, --help` | Show this command's help and exit. |

| Exit | Meaning |
|---|---|
| 0 | The command completed successfully. |
| 1 | Invalid arguments or unknown subcommand. |

### `switchyard skill`

Print the agent skill, skills/switchyard/SKILL.md, as markdown. Needs no app and no repository.

Usage: `switchyard skill`

| Exit | Meaning |
|---|---|
| 0 | The skill markdown was printed. |
| 1 | Invalid arguments — skill takes no arguments. |

### `switchyard open`

Open the repository at a path (default .) in the app, or focus its window, and bring the app to the front. `switchyard <dir>` is the same command when <dir> is an existing directory.

Usage: `switchyard open [<path>]`

| Exit | Meaning |
|---|---|
| 0 | The repository's window is shown and the app is active. result: {path, window} — path is the repository's working tree top (a linked worktree's own top), window is "opened" when the repository was not on screen, "focused" when its window already was. Launches the app if it is not running. |
| 1 | Invalid arguments — open takes at most one path and no flags. |
| 2 | The broker could not be reached. |
| 6 | The path is not an existing directory inside a git repository. Checked before the app is reached: nothing is launched and no window opens. |

| Result field | Type | Meaning |
|---|---|---|
| `path` | string | The repository's working tree top level, absolute. |
| `window` | string | "opened" or "focused". |

### `switchyard whereami`

Report branch, upstream, ahead/behind, and worktree status in one call.

Usage: `switchyard whereami`

| Exit | Meaning |
|---|---|
| 0 | The command completed and returned repository status. |
| 6 | The working directory is not inside a git repository. |

| Result field | Type | Meaning |
|---|---|---|
| `ahead` | int, optional | Number of commits ahead of the upstream. Absent when there is no upstream to compare against. |
| `behind` | int, optional | Number of commits behind the upstream. Absent when there is no upstream to compare against. |
| `branch` | string, optional | The branch name, e.g. "main". Absent when HEAD is detached. |
| `conflictCount` | int | Number of paths with unmerged entries in the index — one per conflicted file, regardless of how many stage entries it has. |
| `hasConflicts` | bool | True when the index contains unmerged (conflicted) entries. Derived from conflictCount. |
| `headOID` | string | The seven-character short form of HEAD's object id, e.g. "a1b2c3d". Not the full SHA — see rawHead for that. |
| `isMidCherryPick` | bool | True when a cherry-pick is in progress. |
| `isMidMerge` | bool | True when a merge is in progress. |
| `isMidRebase` | bool | True when a rebase is in progress. |
| `isMidRevert` | bool | True when a revert is in progress. |
| `rawHead` | string | The full form of HEAD's object id, for debugging. A full SHA, or empty on a fresh repository with no commits yet. |
| `stagedCount` | int | Number of files with staged changes. |
| `stashCount` | int | Number of stash entries. |
| `unstagedCount` | int | Number of files with unstaged changes. |
| `untrackedCount` | int | Number of untracked entries, as `status` lists them: the same from any directory, a wholly untracked directory counted once. |
| `upstream` | string, optional | The upstream ref, e.g. "origin/main". Absent when none is set or on a detached HEAD. |

### `switchyard status`

Report the per-file worktree status, as `git status --porcelain=v2` sees it.

Usage: `switchyard status`

| Exit | Meaning |
|---|---|
| 0 | The command completed and returned the worktree status. |
| 6 | The working directory is not inside a git repository. |

### `switchyard conflicts`

Report every conflicted path in the index, with the blob id and mode of each stage.

Usage: `switchyard conflicts`

| Exit | Meaning |
|---|---|
| 0 | The command completed and returned the conflicts surface: the conflicted paths, plus rerereReplayed — the paths where a recorded rerere resolution has been replayed into the working file during the live conflict (#0065). |
| 6 | The working directory is not inside a git repository. |

### `switchyard wt`

Report the repository's worktrees, as `git worktree list --porcelain` sees them.

Usage: `switchyard wt list`

| Exit | Meaning |
|---|---|
| 0 | The command completed and returned the worktree list. |
| 1 | Missing or unknown wt subcommand. |
| 6 | The working directory is not inside a git repository. |

### `switchyard wt where`

Report the current worktree's name, path, git dir, common dir, and the main worktree's path.

Usage: `switchyard wt where`

| Exit | Meaning |
|---|---|
| 0 | The command completed and returned the worktree context. |
| 6 | The working directory is not inside a git repository. |

### `switchyard hunks`

Report the per-file diff hunks for one area, staged or unstaged, or for one commit.

Usage: `switchyard hunks (--staged | --unstaged | --commit <rev>)`

| Flag | Meaning |
|---|---|
| `--commit <rev>` | The diff the commit introduced; its hunk ids are the ids `split <rev> <hunkID>` takes. |
| `--staged` | Diff HEAD against the index, as `git diff --cached` sees it. |
| `--unstaged` | Diff the index against the worktree. |

| Exit | Meaning |
|---|---|
| 0 | The command completed and returned the hunks. |
| 1 | The selector is missing, unknown, or duplicated — pass exactly one of --staged, --unstaged, or --commit <rev>. |
| 4 | With --commit, the revision does not name a commit. |
| 6 | The working directory is not inside a git repository. |

### `switchyard log`

List the commit history reachable from HEAD (or a given range), newest first.

Usage: `switchyard log [<range>...]`

| Exit | Meaning |
|---|---|
| 0 | The command completed and returned the commit log. |
| 1 | An option flag was passed; log takes only range arguments, e.g. main..HEAD. |
| 6 | The working directory is not inside a git repository. |

### `switchyard graph`

List the commit DAG as lane-assigned rows, one per commit, newest first.

Usage: `switchyard graph [--limit <n>]`

| Flag | Meaning |
|---|---|
| `--limit <n>` | Cap the number of rows, newest first (git rev-list --max-count). |

| Exit | Meaning |
|---|---|
| 0 | The command completed and returned the graph rows. |
| 1 | A flag was malformed, unknown, or repeated — the only accepted form is --limit <n> with a positive integer value. |
| 6 | The working directory is not inside a git repository. |

### `switchyard verify`

Report git's verification verdict for the signature on the one commit its revision argument names (e.g. HEAD).

Usage: `switchyard verify <revision>`

| Exit | Meaning |
|---|---|
| 0 | The command completed and returned the verification verdict. A bad or missing signature is still a completed command — the verdict is in the payload. |
| 1 | The revision argument is missing, duplicated, or looks like a flag — pass exactly one revision, e.g. verify HEAD. |
| 6 | The working directory is not inside a git repository, or the revision could not be read. |

### `switchyard absorb`

Distribute the staged hunks into the commits that last touched their lines.

Usage: `switchyard absorb [--dry-run]`

| Flag | Meaning |
|---|---|
| `--dry-run` | Report the planned distribution without touching anything. |

| Exit | Meaning |
|---|---|
| 0 | The command completed — hunks were absorbed, or there was nothing to do (nothing staged, no confident hunk, or a --dry-run plan). The payload reports the distribution either way; hunks with no confident target stay staged and are reported, never guessed. When hunks were absorbed it also carries entryID, the journal entry the rewrite was recorded under, with its old-to-new commit mapping — pass it to rewrite-diff. |
| 1 | Invalid arguments — an unknown or duplicated flag. The only accepted form is an optional --dry-run. |
| 4 | The absorb could not be completed for a reason the other codes do not name — a signing failure among them. |
| 6 | The working directory is not inside a git repository. Nothing was touched. |
| 8 | Blocked on conflicts (blocked_on_conflicts) — the index already held unmerged entries, or the autosquash rebase could not apply cleanly and is left in progress, resumable. |

### `switchyard split`

Split one commit into two commits along a hunk boundary.

Usage: `switchyard split <commit> <hunkID> [--first <message>] [--second <message>] [--sign | --no-sign]`

| Flag | Meaning |
|---|---|
| `--first <message>` | The first half's commit message (default: the original commit's). |
| `--no-sign` | Never sign, even when commit.gpgsign is true. |
| `--second <message>` | The second half's commit message (default: the original commit's). |
| `--sign` | Sign both halves and the replayed descendants, even when commit.gpgsign is false. |

| Exit | Meaning |
|---|---|
| 0 | The split completed; the payload carries both new commit oids. The second half's tree equals the original commit's tree, and any descendants were replayed onto the new pair. It also carries entryID, the journal entry the rewrite was recorded under, with its old-to-new commit mapping — pass it to rewrite-diff. |
| 1 | Invalid arguments — split requires exactly two positional arguments <commit> <hunkID>; an unknown, duplicated, or value-missing flag; or both --sign and --no-sign. |
| 4 | The split could not be completed for a reason the other codes do not name — an unknown hunk id (list the commit's ids with hunks --commit <commit>), a commit with fewer than two hunks, a commit not on the caller's branch, or a signing failure among them. |
| 6 | The working directory is not inside a git repository. Nothing was touched. |
| 8 | Blocked on conflicts (blocked_on_conflicts) — the index already held unmerged entries, or the descendant cherry-pick could not apply cleanly and is left in progress, resumable. |

### `switchyard reword`

Rewrite one commit's message without invoking an editor.

Usage: `switchyard reword <commit> --message <message> [--sign | --no-sign]`

| Flag | Meaning |
|---|---|
| `--message <message>` | The commit's new message, passed as a flag — GIT_EDITOR is never invoked. |
| `--no-sign` | Never sign, even when commit.gpgsign is true. |
| `--sign` | Sign the rebuilt commit and the replayed descendants, even when commit.gpgsign is false. |

| Exit | Meaning |
|---|---|
| 0 | The reword completed; the payload carries the branch's new head oid. The commit was rebuilt with its original tree and parents, and any descendants were replayed onto it. It also carries entryID, the journal entry the rewrite was recorded under, with its old-to-new commit mapping — pass it to rewrite-diff. |
| 1 | Invalid arguments — reword requires exactly one positional argument <commit> and one --message <message>; an unknown, duplicated, or value-missing flag; or both --sign and --no-sign. |
| 4 | The reword could not be completed for a reason the other codes do not name — an unknown commit, a commit not on the caller's branch, an already-matching message, or a signing failure among them. |
| 6 | The working directory is not inside a git repository. Nothing was touched. |
| 8 | Blocked on conflicts (blocked_on_conflicts) — the index already held unmerged entries, or the descendant cherry-pick could not apply cleanly and is left in progress, resumable. |

### `switchyard drop`

Remove one commit from the branch, its changes and all.

Usage: `switchyard drop <commit> [--sign | --no-sign]`

| Flag | Meaning |
|---|---|
| `--no-sign` | Never sign, even when commit.gpgsign is true. |
| `--sign` | Sign the replayed descendants, even when commit.gpgsign is false. |

| Exit | Meaning |
|---|---|
| 0 | The drop completed; the payload carries the branch's new head oid. The commit's changes are gone, and its descendants were replayed onto its parent. It also carries entryID, the journal entry the rewrite was recorded under, with its old-to-new commit mapping — pass it to rewrite-diff. |
| 1 | Invalid arguments — drop requires exactly one positional argument <commit>; an unknown, duplicated, or value-missing flag (drop takes no --message or --before/--after); or both --sign and --no-sign. |
| 4 | The drop could not be completed for a reason the other codes do not name — an unknown commit, a commit not on the caller's branch, a merge commit (dropping one would silently lose its second parent), the chain's root, or a signing failure among them. |
| 6 | The working directory is not inside a git repository. Nothing was touched. |
| 8 | Blocked on conflicts (blocked_on_conflicts) — the index already held unmerged entries, or the descendant cherry-pick could not apply cleanly and is left in progress, resumable. |

### `switchyard reorder`

Move one commit to immediately before or after another commit on the branch.

Usage: `switchyard reorder <commit> (--before <ref> | --after <ref>) [--sign | --no-sign]`

| Flag | Meaning |
|---|---|
| `--after <ref>` | Move the commit to immediately after this reference commit. |
| `--before <ref>` | Move the commit to immediately before this reference commit. |
| `--no-sign` | Never sign, even when commit.gpgsign is true. |
| `--sign` | Sign the replayed commits, even when commit.gpgsign is false. |

| Exit | Meaning |
|---|---|
| 0 | The reorder completed; the payload carries the branch's new head oid. The commit now sits immediately before or after the reference, and the commits between were replayed in the new order. The branch's final tree is unchanged. It also carries entryID, the journal entry the rewrite was recorded under, with its old-to-new commit mapping — pass it to rewrite-diff. |
| 1 | Invalid arguments — reorder requires exactly one positional argument <commit> and exactly one of --before <ref> or --after <ref>; an unknown, duplicated, or value-missing flag (reorder takes no --message); or both --sign and --no-sign. |
| 4 | The reorder could not be completed for a reason the other codes do not name — an unknown commit or reference, a target off the branch's first-parent chain (a cross-branch reorder is a rebase, not a reorder), the chain's root, a commit already at the requested position, or a signing failure among them. |
| 6 | The working directory is not inside a git repository. Nothing was touched. |
| 8 | Blocked on conflicts (blocked_on_conflicts) — the index already held unmerged entries, or the replay could not apply cleanly and is left in progress, resumable. |

### `switchyard revert`

Apply the inverse of one commit to the current branch as a new commit.

Usage: `switchyard revert <commit> [--sign | --no-sign]`

| Flag | Meaning |
|---|---|
| `--no-sign` | Never sign, even when commit.gpgsign is true. |
| `--sign` | Sign the inverse commit, even when commit.gpgsign is false. |

| Exit | Meaning |
|---|---|
| 0 | The revert completed; the payload carries the branch's new head oid — the inverse commit git created, with git's default Revert "<subject>" message. |
| 1 | Invalid arguments — revert requires exactly one positional argument <commit>; an unknown or duplicated flag (revert takes no --message or --before/--after); or both --sign and --no-sign. |
| 4 | The revert could not be completed for a reason the other codes do not name — an unknown commit, a merge commit (reverting one needs git's -m parent selection, not offered here), or a signing failure among them. |
| 6 | The working directory is not inside a git repository. Nothing was touched. |
| 8 | Blocked on conflicts (blocked_on_conflicts) — the index already held unmerged entries, or the inverse change could not apply cleanly and the revert is left in progress, resumable (REVERT_HEAD and the conflicted stages left in place). |

### `switchyard cherry-pick`

Replay one commit from elsewhere onto the current branch as a new commit.

Usage: `switchyard cherry-pick <commit> [--sign | --no-sign]`

| Flag | Meaning |
|---|---|
| `--no-sign` | Never sign, even when commit.gpgsign is true. |
| `--sign` | Sign the replayed commit, even when commit.gpgsign is false. |

| Exit | Meaning |
|---|---|
| 0 | The pick completed; the payload carries the branch's new head oid — the replayed commit git created, with the picked commit's own message. |
| 1 | Invalid arguments — cherry-pick requires exactly one positional argument <commit>; an unknown or duplicated flag (cherry-pick takes no --message or --before/--after); or both --sign and --no-sign. |
| 4 | The pick could not be completed for a reason the other codes do not name — an unknown commit, a commit already reachable from the current branch, a merge commit (picking one needs git's -m parent selection, not offered here), or a signing failure among them. |
| 6 | The working directory is not inside a git repository. Nothing was touched. |
| 8 | Blocked on conflicts (blocked_on_conflicts) — the index already held unmerged entries, or the commit could not apply cleanly and the pick is left in progress, resumable (CHERRY_PICK_HEAD and the conflicted stages left in place). |

### `switchyard merge`

Merge a branch into the current branch, stating the fast-forward intent explicitly.

Usage: `switchyard merge <branch> (--ff-only | --no-ff) [--message <message>] [--allow-unrelated] [--sign | --no-sign]`

| Flag | Meaning |
|---|---|
| `--allow-unrelated` | Allow merging histories that share no common ancestor. |
| `--ff-only` | Refuse unless the target can be reached by fast-forward; never creates a merge commit. |
| `--message <message>` | The merge commit's message, passed as a flag — GIT_EDITOR is never invoked. A fast-forward creates no commit and ignores it. |
| `--no-ff` | Always create a merge commit, even when a fast-forward is possible. |
| `--no-sign` | Never sign, even when commit.gpgsign is true. |
| `--sign` | Sign the merge commit, even when commit.gpgsign is false. |

| Exit | Meaning |
|---|---|
| 0 | The merge completed; the payload carries the new head oid and whether the merge fast-forwarded. A fast-forward moved the branch straight to the target commit; --no-ff created a merge commit with two parents. |
| 1 | Invalid arguments — merge requires exactly one positional argument <branch> and exactly one of --ff-only or --no-ff (git's fast-forward guess is never a default); an unknown, duplicated, or value-missing flag; or both --sign and --no-sign. |
| 4 | The merge could not be completed for a reason the other codes do not name — an unknown branch, an already-up-to-date target, unrelated histories without --allow-unrelated, a target --ff-only cannot reach, or a signing failure among them. |
| 6 | The working directory is not inside a git repository. Nothing was touched. |
| 8 | Blocked on conflicts (blocked_on_conflicts) — the index already held unmerged entries (refused, nothing touched), or the merge itself conflicted and is left in progress, resumable with MERGE_HEAD present. |

### `switchyard rewrite-diff`

Compare one journal entry's rewritten commits against their originals with git range-diff.

Usage: `switchyard rewrite-diff <journal-entry-id>`

| Exit | Meaning |
|---|---|
| 0 | The diff computed for an entry id that reword, drop, reorder, rebase-onto, split, absorb or commit --amend returned as entryID (the app's squash and fixup record one too) (or that the post-rewrite hook recorded); the payload carries the entry id, which storage shape served the mapping, the ranges compared, and the parsed pair rows (identical, modified, dropped, added). Read-only: nothing was touched. |
| 1 | Invalid arguments — rewrite-diff requires exactly one positional argument <journal-entry-id>, a 26-character journal entry id, and takes no flags. |
| 4 | The diff could not be served — the id names no journal or observed entry, the entry stores no rewrite mapping (an operation that rewrote nothing, or one whose replay could not be paired), or git range-diff failed or its output did not parse. |
| 6 | The working directory is not inside a git repository. Nothing was touched. |

### `switchyard rerere`

Report what git rerere has recorded: the repository's recorded conflict resolutions and whether rerere is enabled.

Usage: `switchyard rerere status [--json]`

| Flag | Meaning |
|---|---|
| `--json` | The global --json flag: print the JSON envelope instead of plain text. |

| Exit | Meaning |
|---|---|
| 0 | The status computed; the payload carries whether rerere is enabled and one entry per recorded or known resolution — its conflict id, the live paths attributed to it, and which of them currently carry the replay. Read-only: no git rerere subcommand is invoked, nothing was touched. |
| 1 | Invalid arguments — rerere requires exactly one subcommand, status, and takes at most the --json flag; an unknown subcommand or flag, a bare rerere, or a duplicated --json. |
| 4 | The status could not be served — the rerere state (rr-cache, MERGE_RR) could not be read or parsed. |
| 6 | The working directory is not inside a git repository. Nothing was touched. |

### `switchyard review`

Push a diff to the app and block until the human decides, returning the decision as structured data.

Usage: `switchyard review (<range> | --staged) --wait [--timeout <seconds>]`

| Flag | Meaning |
|---|---|
| `--staged` | Review the staged changes (HEAD against the index) instead of a range. |
| `--timeout <seconds>` | Give up the wait after this many seconds (default 3600). On expiry the CLI exits 10 with a typed timeout outcome — never a rejection. |
| `--wait` | Block until the human decides. Required in this build; a non-blocking form does not exist yet. |

| Exit | Meaning |
|---|---|
| 0 | The human approved or amended; the payload is the review reply. Amend is not a rejection — its editedPatch carries the edited patch. |
| 1 | Invalid arguments — missing --wait, no selector, both a range and --staged, or a malformed --timeout. |
| 3 | The Switchyard app is not running. Review never launches the app. |
| 4 | The request was superseded by a newer review for the same repository, or the app could not serve it — no decision was received. |
| 5 | The app quit before the human decided — never reported as a decision. |
| 7 | The human rejected the review; the payload still carries the full reply with ok:true. |
| 10 | No decision arrived within --timeout — a typed timeout outcome, never a rejection and never an app failure. |

### `switchyard ask`

Ask the human a question in the app and block until they pick an option, decline, or the wait times out.

Usage: `switchyard ask <question> --options <a,b,c> [--timeout <seconds>]`

| Flag | Meaning |
|---|---|
| `--options <a,b,c>` | The answer options, comma-separated, presented in this order. Required; an empty list or an empty option is a usage refusal. |
| `--timeout <seconds>` | Give up the wait after this many seconds (default 3600). On expiry the CLI exits 10 with a typed timeout outcome — never a decline. A queued ask's timer starts when it reaches the head of its repository's queue. |

| Exit | Meaning |
|---|---|
| 0 | The human picked an option; the payload is the ask reply (optionIndex, optionText, optional message). |
| 1 | Invalid arguments — no question, no --options, an empty option in the list, or a malformed --timeout. |
| 3 | The Switchyard app is not running. Ask never launches the app. |
| 5 | The app quit before the human decided — never reported as a decision. |
| 7 | The human declined to answer; the payload still carries the declined reply with ok:true. |
| 10 | No answer arrived within --timeout — a typed timeout outcome, never a decline and never an app failure. |

### `switchyard resolve`

Open the three-way merge UI for the repository's conflicts and block until the human resolves them, cancels, or the wait times out.

Usage: `switchyard resolve [<pathspec>] --wait [--timeout <seconds>]`

| Flag | Meaning |
|---|---|
| `--timeout <seconds>` | Give up the wait after this many seconds (default 3600). On expiry the CLI exits 10 with a typed timeout outcome — never a cancellation. |
| `--wait` | Block until the human resolves or cancels. Required in this build; a non-blocking form does not exist yet. |

| Exit | Meaning |
|---|---|
| 0 | The human resolved every conflicted path; the payload is the resolve reply (per-path resolutions). With nothing conflicted in the pathspec's scope it returns at once, without waiting or showing the human anything, and the resolutions list is empty. |
| 1 | Invalid arguments — missing --wait, more than one pathspec, an empty pathspec, or a malformed --timeout. |
| 3 | The Switchyard app is not running. Resolve never launches the app. |
| 4 | The request was superseded by a newer resolve for the same repository, or the app could not serve it — no reply was received. |
| 5 | The app quit before the human decided — never reported as a decision. |
| 7 | The human cancelled; nothing was staged and nothing was touched; the payload still carries the cancelled reply with ok:true. |
| 8 | Conflicts remain after the reply (blocked_on_conflicts) — some paths were left unresolved; the payload still carries the reply with ok:true. |
| 10 | No reply arrived within --timeout — a typed timeout outcome, never a cancellation and never an app failure. |

### `switchyard watch`

Stream repository and app events as newline-delimited JSON until detached.

Usage: `switchyard watch [<repository-path>] [--timeout <seconds>]`

| Flag | Meaning |
|---|---|
| `--timeout <seconds>` | Detach after this many seconds, exiting 0. Without it the session runs until the CLI detaches (Ctrl-C) or the app ends it. |

| Exit | Meaning |
|---|---|
| 0 | The session ended cleanly — Ctrl-C, the --timeout deadline, or the app's detached/timedOut reply. |
| 1 | Invalid arguments — a malformed --timeout, an unknown flag, or more than one repository path. |
| 3 | The Switchyard app is not running. Watch never launches the app. |
| 5 | The app terminated the session (shutting down) or quit mid-stream — never reported as a detach. |

### `switchyard tag`

Create a lightweight or annotated tag at a commit, or delete a tag.

Usage: `switchyard tag (<name> <commit> [--annotate] [--message <message>] [--sign | --no-sign] | --delete <name>)`

| Flag | Meaning |
|---|---|
| `--annotate` | Create an annotated tag (implied by --message). Requires a message. |
| `--delete` | Delete the tag <name> (git tag --delete), lightweight or annotated. One journal entry: undo restores it. Takes no other flag. |
| `--message <message>` | The tag's message, passed as a flag — implies an annotated tag; GIT_EDITOR is never invoked. |
| `--no-sign` | Never sign, even when tag.gpgsign is true. |
| `--sign` | Sign the annotated tag, even when tag.gpgsign is false. |

| Exit | Meaning |
|---|---|
| 0 | The tag was created or deleted; the payload carries the ref, the object it names or named (the tag object when annotated, the commit when lightweight), and whether it is annotated. A deletion is one journal entry, operation tag-delete, that undo restores. |
| 1 | Invalid arguments — tag requires exactly two positional arguments <name> <commit>, or --delete and exactly one <name> with no other flag; an unknown, duplicated, or value-missing flag; or both --sign and --no-sign. |
| 4 | The tag could not be created for a reason the other codes do not name — an invalid name, an existing tag name, a `/`-boundary clash with an existing tag, an unknown commit, a missing message on an annotated tag, a signing intent on a lightweight tag, or a signing failure among them. |
| 6 | Not a repository; or, with --delete, there is no tag of that name. Nothing was touched. |

### `switchyard branch`

Create, rename, or delete a local branch, or set its upstream.

Usage: `switchyard branch (create <name> [<start>] | rename <old> <new> | delete <name> [--force] | upstream <name> <upstream>)`

| Flag | Meaning |
|---|---|
| `--force` | With delete: delete an unmerged branch, whose commits would otherwise be lost (the journal records the deletion). |

| Exit | Meaning |
|---|---|
| 0 | The operation completed; the payload carries the ref, the branch's tip (for delete, the tip the deleted ref held), and for rename whether HEAD's symref followed, for upstream the upstream's full ref name. |
| 1 | Invalid arguments — branch requires create, rename, delete, or upstream with its own positional grammar (create <name> [<start>], rename <old> <new>, delete <name> [--force], upstream <name> <upstream>); an unknown flag is refused too (only delete takes --force). |
| 4 | The operation could not be completed for a reason the other codes do not name — an invalid name, an existing name, a `/`-boundary clash, an unknown revision or branch or upstream, deleting the checked-out branch or one a linked worktree holds, or an unmerged branch without --force among them. |
| 6 | The working directory is not inside a git repository. Nothing was touched. |

### `switchyard rebase-onto`

Replay the current branch's commits onto the named base commit.

Usage: `switchyard rebase-onto <commit> [--sign | --no-sign]`

| Flag | Meaning |
|---|---|
| `--no-sign` | Never sign, even when commit.gpgsign is true. |
| `--sign` | Sign the replayed commits, even when commit.gpgsign is false. |

| Exit | Meaning |
|---|---|
| 0 | The rebase completed; the payload carries the branch's new head oid. The branch's commits after the merge-base with the base were replayed onto the base, and the branch ref moved once at the end. The commits the two lines share keep their original oids. It also carries entryID, the journal entry the rewrite was recorded under, with its old-to-new commit mapping — pass it to rewrite-diff. |
| 1 | Invalid arguments — rebase-onto requires exactly one positional argument <commit>; an unknown, duplicated, or value-missing flag (rebase-onto takes no --message or --before/--after); or both --sign and --no-sign. |
| 4 | The rebase could not be completed for a reason the other codes do not name — an unknown base, a detached HEAD, a base that already contains the branch or that the branch is already based on, a base with no common history, or a signing failure among them. |
| 6 | The working directory is not inside a git repository. Nothing was touched. |
| 8 | Blocked on conflicts (blocked_on_conflicts) — the replay could not apply cleanly and is left in progress, resumable. |

### `switchyard set-tip`

Move the current branch's tip to the named commit without replaying anything.

Usage: `switchyard set-tip <commit>`

| Exit | Meaning |
|---|---|
| 0 | The tip was set; the payload carries the branch's new head oid. The branch ref moved transactionally inside one journal checkpoint; the index and working tree were not touched, and undo restores the pre-state exactly. |
| 1 | Invalid arguments — set-tip requires exactly one positional argument <commit> and takes no flags. |
| 4 | The tip could not be set for a reason the other codes do not name — an unknown commit, a detached HEAD, a tip that already names the target, or a target no local branch names among them. |
| 6 | The working directory is not inside a git repository. Nothing was touched. |

### `switchyard stage`

Stage whole paths, or unstaged hunks by id, into the index.

Usage: `switchyard stage (<path>... | --hunk <id>...)`

| Flag | Meaning |
|---|---|
| `--hunk <id>` | Stage this unstaged hunk, by the id `switchyard hunks --unstaged` prints. Repeatable; not combinable with paths. |

| Exit | Meaning |
|---|---|
| 0 | The paths or hunks were staged; the payload echoes them as paths or hunks. One journal entry, operation stage. |
| 1 | Invalid arguments — no path and no --hunk, both paths and --hunk, --hunk without an id, or an unknown flag. A path that starts with - goes after --. |
| 4 | The request failed for a reason the other codes do not name. |
| 6 | Not a repository, a path git cannot match, or a hunk id that is unknown, stale, or a conflicted file's combined hunk; nothing was staged. |

### `switchyard unstage`

Unstage whole paths, or staged hunks by id, leaving the worktree untouched.

Usage: `switchyard unstage (<path>... | --hunk <id>...)`

| Flag | Meaning |
|---|---|
| `--hunk <id>` | Unstage this staged hunk, by the id `switchyard hunks --staged` prints. Repeatable; not combinable with paths. |

| Exit | Meaning |
|---|---|
| 0 | The paths or hunks were unstaged; the payload echoes them as paths or hunks. A staged rename named by its new path is unstaged whole. One journal entry, operation unstage. |
| 1 | Invalid arguments — no path and no --hunk, both paths and --hunk, --hunk without an id, or an unknown flag. A path that starts with - goes after --. |
| 4 | The request failed for a reason the other codes do not name. |
| 6 | Not a repository, or a hunk id that is unknown or stale; nothing was unstaged. |

### `switchyard commit`

Commit the index as it stands, or amend HEAD, without invoking an editor.

Usage: `switchyard commit [--message <message>] [--amend] [--sign | --no-sign]`

| Flag | Meaning |
|---|---|
| `--amend` | Replace HEAD with a commit of the index and the message. Refused when a remote-tracking branch already contains HEAD. |
| `--message <message>` | The commit message, passed as a flag — GIT_EDITOR is never invoked. Required unless --amend, which otherwise keeps HEAD's message. |
| `--no-sign` | Never sign, even when commit.gpgsign is true. |
| `--sign` | Sign the commit, even when commit.gpgsign is false. |

| Exit | Meaning |
|---|---|
| 0 | The commit was created; the payload carries its full oid and whether it amended HEAD. Hooks ran. One journal entry, operation commit or amend. With --amend it also carries entryID, the journal entry the amend was recorded under, with its old-to-new commit mapping — pass it to rewrite-diff. |
| 1 | Invalid arguments — no --message without --amend, a positional argument, a duplicated or value-missing flag, an unknown flag, or both --sign and --no-sign. |
| 4 | The request failed for a reason the other codes do not name. |
| 6 | Not a repository; git refused the commit (nothing staged, a hook exited non-zero, unresolved conflicts, an empty message); or --amend was refused (no commits yet, or HEAD is already on a remote-tracking branch). |
| 9 | Signing failed (signing_failed); no commit was written. |

| Result field | Type | Meaning |
|---|---|---|
| `amended` | bool | True when --amend replaced HEAD rather than adding a child of it. |
| `oid` | string | The new commit's full object id. |

### `switchyard discard`

Throw away unstaged changes to whole paths, or unstaged hunks by id. Staged changes are kept.

Usage: `switchyard discard (<path>... | --hunk <id>...)`

| Flag | Meaning |
|---|---|
| `--hunk <id>` | Discard this unstaged hunk, by the id `switchyard hunks --unstaged` prints. Repeatable; not combinable with paths. |

| Exit | Meaning |
|---|---|
| 0 | The changes were discarded: tracked paths went back to their index version, untracked paths were deleted, hunks were reverse-applied. One journal entry, operation discard; `switchyard undo` brings every byte back. |
| 1 | Invalid arguments — no path and no --hunk, both paths and --hunk, --hunk without an id, or an unknown flag. A path that starts with - goes after --. |
| 4 | The request failed for a reason the other codes do not name. |
| 6 | Not a repository; a path that is conflicted, intent-to-add, a nested repository, a submodule, or has no unstaged change; or a hunk id that is unknown or stale. Nothing was discarded. |

### `switchyard fetch`

Fetch every remote (git fetch --all), or one. Never prompts for credentials.

Usage: `switchyard fetch [<remote>]`

| Exit | Meaning |
|---|---|
| 0 | The fetch completed; the payload lists the remotes fetched. One journal entry, operation fetch, written first: undo puts the remote-tracking refs back. |
| 1 | Invalid arguments — fetch takes at most one <remote>, and no flags. |
| 4 | The request failed for a reason the other codes do not name. |
| 6 | Not a repository; no remote of that name; or git fetch failed — an unreachable remote or a missing credential (terminal prompts are disabled). |

### `switchyard pull`

Fetch the current branch's upstream and fast-forward to it. Never merges or rebases.

Usage: `switchyard pull`

| Exit | Meaning |
|---|---|
| 0 | The branch is up to date or was fast-forwarded; the payload says which. One journal entry, operation pull: undo puts the branch, index, worktree and remote-tracking refs back. |
| 1 | Invalid arguments — pull takes none. |
| 4 | The request failed for a reason the other codes do not name. |
| 6 | Not a repository, a detached HEAD, a branch with no upstream, a branch that has diverged from its upstream (not possible to fast-forward), or a failed fetch. |

| Result field | Type | Meaning |
|---|---|---|
| `from` | string, optional | The branch's full oid before the fast-forward. Absent when upToDate. |
| `outcome` | string (fastForwarded, upToDate) | Whether the branch already contained its upstream or moved forward to it. |
| `to` | string, optional | The branch's full oid after the fast-forward. Absent when upToDate. |

### `switchyard push`

Push the current branch to its upstream, or to the same name on origin (setting the upstream). Never forces.

Usage: `switchyard push`

| Exit | Meaning |
|---|---|
| 0 | The push completed; the payload names the remote, the ref updated there, and whether the upstream was set. Its journal entry is written after the push, and undo refuses to cross it. |
| 1 | Invalid arguments — push takes none. |
| 4 | The request failed for a reason the other codes do not name. |
| 6 | Not a repository, a detached HEAD, no remote, several remotes and none named origin, an upstream in this repository, or git push failed — rejected as non-fast-forward, a hook refused, or a missing credential. Nothing was journaled. |

| Result field | Type | Meaning |
|---|---|---|
| `remote` | string | The remote pushed to, e.g. "origin". |
| `remoteRef` | string | The full ref updated on the remote, e.g. "refs/heads/main". |
| `setUpstream` | bool | True when this push also set the branch's upstream (the branch had none). |

### `switchyard stash`

List, push, apply, pop or drop stashes. A subcommand is required.

Usage: `switchyard stash (list | push [--message <message>] [--include-untracked] | apply <stash> [--index] | pop <stash> [--index] | drop <stash>)`

| Flag | Meaning |
|---|---|
| `--include-untracked` | With push: stash untracked files too (git's default is not to). |
| `--index` | With apply or pop: bring staged changes back staged, not unstaged. |
| `--message <message>` | With push: the stash's message. |

| Exit | Meaning |
|---|---|
| 0 | Done. list: {stashes:[…]}, newest first. push: the new stash@{0}. apply/pop: {oid, outcome:"applied"}. drop: {dropped: oid}. Each mutating subcommand is one journal entry. |
| 1 | Invalid arguments — no or an unknown subcommand, a flag another subcommand owns, a missing or extra <stash>, or a duplicated flag. <stash> is stash@{n}, n, or a full oid from stash list. |
| 4 | The request failed for a reason the other codes do not name. |
| 6 | Not a repository; no commits; nothing to stash; unresolved conflicts; an intent-to-add path; a <stash> the list does not hold; or git refused the apply (local changes or an untracked file in the way, --index not applicable). |
| 8 | apply or pop conflicted (blocked_on_conflicts) — ok:true, outcome "conflicted", conflictedPaths listed; git applied what it could and kept the stash. Resolve, or undo. |

### `switchyard undo`

Undo the last journaled operations in this worktree, as Edit ▸ Undo does.

Usage: `switchyard undo [--steps <n>]`

| Flag | Meaning |
|---|---|
| `--steps <n>` | How many operations to undo (a positive integer, default 1). All or nothing. |

| Exit | Meaning |
|---|---|
| 0 | Every step was restored; the payload lists each step's entry, the operation it undid, and the pieces restored. |
| 1 | Invalid arguments — --steps without a positive integer, or anything else. |
| 4 | The request failed for a reason the other codes do not name. |
| 6 | Not a repository; fewer operations than --steps remain; the walk would cross a push (the remote already has it) or a remote rename or removal (a remote's configuration is not journaled); or a restore was refused. Nothing was changed by a refused walk. |

### `switchyard redo`

Redo operations undone in this worktree, as Edit ▸ Redo does.

Usage: `switchyard redo [--steps <n>]`

| Flag | Meaning |
|---|---|
| `--steps <n>` | How many undone operations to redo (a positive integer, default 1). All or nothing. |

| Exit | Meaning |
|---|---|
| 0 | Every step was restored; the payload lists each step's entry and the pieces restored. |
| 1 | Invalid arguments — --steps without a positive integer, or anything else. |
| 4 | The request failed for a reason the other codes do not name. |
| 6 | Not a repository; fewer undone operations than --steps remain (a new operation since the undo ends the redo run); or a restore was refused. |

### `switchyard switch`

Switch to a branch, check out a remote branch as a new tracking branch, or detach at a commit. Never discards local changes.

Usage: `switchyard switch (<branch> | --track <remote-branch> | --detach <commit>)`

| Flag | Meaning |
|---|---|
| `--detach <commit>` | Detach HEAD at <commit>. |
| `--track <remote-branch>` | Create the local branch named after <remote-branch> without its remote (origin/x → x), tracking it, and switch to it. |

| Exit | Meaning |
|---|---|
| 0 | Switched; the payload carries HEAD's oid, the branch (absent when detached) and the journal operation (switch, switch-track or switch-detach). One journal entry: undo puts HEAD, the index and the working tree back (a branch --track created stays). |
| 1 | Invalid arguments — not exactly one target, both --track and --detach, or an unknown flag. |
| 4 | The request failed for a reason the other codes do not name. |
| 6 | Nothing was touched and nothing journaled: not a repository; an unknown branch, remote branch or commit; already there; the branch is checked out in another worktree; a local branch of that name exists (--track); a rebase, merge, cherry-pick or revert in progress or unresolved conflicts; or local changes the switch would overwrite (the message names them — commit or stash them first). |

| Result field | Type | Meaning |
|---|---|---|
| `branch` | string, optional | The checked-out branch's short name. Absent when HEAD is detached. |
| `head` | string | HEAD's full oid after the switch. |
| `operation` | string (switch, switch-detach, switch-track) | The journal operation recorded; undo names it. |

### `switchyard file-history`

List the commits that changed one file, newest first, following renames (git log --follow). Read-only.

Usage: `switchyard file-history <path> [--revision <rev>]`

| Flag | Meaning |
|---|---|
| `--revision <rev>` | Walk from <rev> instead of HEAD. |

| Exit | Meaning |
|---|---|
| 0 | The payload carries the path, the revision walked from, and commits:[{oid, author, authorTime, subject, status, path, previousPath?}] — status is what the commit did to the file (M, A, D, R, C, T). A path no commit touched is an empty list. Merges are not listed. |
| 1 | Invalid arguments — not exactly one <path>, an unknown or duplicated flag, or a --revision value that is missing or starts with '-'. Use -- before a path that starts with '-'. |
| 4 | The request failed for a reason the other codes do not name. |
| 6 | Not a repository, or git refused the walk (an unknown --revision). |

### `switchyard blame`

Show which commit last changed each line of a file (git blame). Read-only.

Usage: `switchyard blame <path> [--revision <rev>] [--lines <range>]`

| Flag | Meaning |
|---|---|
| `--lines <range>` | Only the lines <start>,<end> — 1-based, inclusive, e.g. 10,20. Bounds the work as well as the output. |
| `--revision <rev>` | Blame the file as of <rev>. Without it, the working tree's file, with uncommitted lines given the all-zero oid. |

| Exit | Meaning |
|---|---|
| 0 | The payload carries the path, the revision (absent for the working tree) and lines:[{oid, finalLine, originalLine, originalPath, author, authorEmail, authorTime, authorTimeZone, summary, isBoundary, content}]. |
| 1 | Invalid arguments — not exactly one <path>, an unknown or duplicated flag, a flag value that is missing or starts with '-', or --lines that is not two positive integers <start>,<end> with start ≤ end. |
| 4 | The request failed for a reason the other codes do not name. |
| 6 | Not a repository, or git refused the blame — no such file (at that revision), an unknown revision, or a --lines range past the end of the file. |

### `switchyard remote`

List, add, re-point, rename, remove or prune remotes. A subcommand is required.

Usage: `switchyard remote (list | add <name> <url> | set-url <name> <url> | rename <old> <new> | remove <name> | prune <name>)`

| Exit | Meaning |
|---|---|
| 0 | Done. list: {remotes:[{name, fetchURL?, pushURLs}]}. add/set-url: {remote, undoable:false} — configuration only, not journaled; undo neither reverses it nor stops at it. rename: {name, previousName, trackingBranches, upstreamOf, undoable:false}; remove: {removed, trackingBranches, upstreamOf, undoable:false} — each writes a journal entry after it succeeds that undo refuses to cross (exit 6), as a push's. prune: {remote, pruned, undoable:true} — one journal entry first; undo brings the pruned branches back. Nothing fetches: add a remote, then fetch <name>. |
| 1 | Invalid arguments — no or an unknown subcommand, the wrong number of arguments for it, or any flag (none is taken). |
| 4 | The request failed for a reason the other codes do not name. |
| 6 | Nothing was changed: not a repository; no remote of that name; a name git would refuse, already in use, or nesting with another remote's (a beside a/b); an empty URL or one with control characters; or git failed (prune could not reach the remote). |

<!-- END GENERATED -->
