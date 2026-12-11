// SkillProse.swift

import Foundation

/// The hand-written half of `skills/switchyard/SKILL.md` (guide §8, §11
/// decision 31). Judgment lives here — when to use which command, what to do
/// on a given exit code. Flags, exit codes and result fields do **not**: they
/// are generated from `CommandRegistry.all` by `renderSkill()`, and
/// `SkillProseTests` fails if any `switchyard …` line below names a command or
/// flag the registry does not have.
///
/// Edit this file, never `SKILL.md`; then run `scripts/generate-skill.sh`.
nonisolated enum SkillProse {

    /// YAML front matter. `name` and `description` are what Claude Code and
    /// other skill loaders read to decide when to load the skill.
    static let frontMatter = """
        ---
        name: switchyard
        description: Drive the Switchyard git client from the shell with the `switchyard` CLI. Read repository state as JSON with `--json` on every call (whereami, status, log, graph, hunks, conflicts), stage and commit (stage, unstage, commit, discard, stash), switch branches (switch), read a file's history and blame (file-history, blame), sync with and manage remotes (fetch, pull, push, remote), rewrite local history without an editor (reword, drop, reorder, split, absorb, rebase-onto), undo any of it (undo, redo), and hand decisions to the human in the Switchyard app (review, ask, resolve). Use in a git repository on a Mac with Switchyard.app installed, instead of raw git for these operations.
        ---

        """

    static let introduction = """
        # switchyard

        `switchyard` is the command-line companion to Switchyard.app, a macOS git client. The app owns \
        the repository engine; the CLI sends each command to it and prints the reply. Every rewrite it \
        performs is recorded in the app's journal, so the human can undo it from the app. \
        `switchyard skill` prints this document.

        ## Before you start

        - Run commands from inside the repository's working tree: the repository is the one containing \
        the current directory. Outside a repository, commands exit 6.
        - Most commands launch Switchyard.app if it is not running. `review`, `ask`, `resolve` and \
        `watch` never launch it: they need a human already at the app, and exit 3 without one. Treat \
        exit 3 from those as "no human available" — do not proceed as if approved.
        - **Pass `--json` on every call.** Without it, output is plain text for a person at a terminal \
        and its wording may change. With it, a command's stdout is exactly one JSON envelope. The \
        exceptions are `--help`, `--version` and `switchyard skill`, which print text, and `watch`, \
        which streams one JSON object per line. Parse `ok` and the exit code; do not scrape stderr.
        - Nothing is interactive. No editor or pager ever opens; messages are passed as flags.
        - Every command that changes the repository writes one journal entry first. `switchyard undo` \
        reverses the last one and `switchyard redo` puts it back; the human's Edit ▸ Undo walks the same \
        journal. Undo stops at a push, and at a remote rename or removal, because neither can be taken \
        back by restoring refs.
        - Each journal entry records which agent ran the command, and the app's Undo list shows it. Pass \
        `--agent <name>` on any command (letters, digits, `-`, `_`, `.`), or set `SWITCHYARD_AGENT` once; \
        under Claude Code (`CLAUDECODE=1`) the name defaults to `claude-code`.
        - Paths are repository-relative, exactly as `status` and `hunks` print them, whatever the \
        current directory.

        """

    static let workflows = """
        ## Workflows

        ### Orient yourself

        ```sh
        switchyard whereami --json
        switchyard status --json
        switchyard log --json main..HEAD
        ```

        `whereami` answers branch, upstream, ahead/behind, and whether a rebase, merge, cherry-pick \
        or revert is in progress, in one call. Check `isMidRebase`, `isMidMerge` and `hasConflicts` \
        before starting any rewrite.

        ### Stage and commit

        ```sh
        switchyard hunks --json --unstaged
        switchyard stage --json src/parser.swift
        switchyard stage --json --hunk 3f2a9c1d0b4e
        switchyard commit --json --message "Parse trailers"
        ```

        Stage whole files by path, or single hunks by the `id` that `hunks` prints; an id goes stale \
        when the file changes, so list again rather than reusing an old one. `commit --amend` without \
        `--message` keeps `HEAD`'s message, and is refused once `HEAD` has been pushed. `discard` \
        throws away unstaged changes without asking; `undo` brings them back.

        ### Undo a mistake

        ```sh
        switchyard undo --json
        switchyard undo --json --steps 3
        switchyard redo --json
        ```

        Each step in the reply names the operation it undid. A walk longer than the journal, or one \
        that would cross a push, is refused whole with exit 6 and changes nothing.

        ### Switch branches

        ```sh
        switchyard switch --json feature
        switchyard switch --json --track origin/feature
        switchyard switch --json --detach v1.2
        ```

        `switch` never discards local changes. A change the switch would overwrite refuses the whole \
        switch with exit 6, naming the files, and nothing is touched: commit them, or `stash push` \
        them, then switch. `undo` switches back.

        ### Read a file's history

        ```sh
        switchyard file-history --json src/parser.swift
        switchyard blame --json src/parser.swift --lines 40,60
        switchyard blame --json src/parser.swift --revision HEAD~3
        ```

        `file-history` follows renames; each commit's `status` says what it did to the file. `blame` \
        without `--revision` reads the working tree, and a line not yet committed has the all-zero \
        oid. Pass `--lines` on a large file: it bounds git's work, not just the output.

        ### Manage remotes

        ```sh
        switchyard remote --json list
        switchyard remote --json add upstream https://example.com/project.git
        switchyard fetch --json upstream
        switchyard remote --json prune origin
        ```

        `remote add` and `remote set-url` change configuration only: they are not journaled, and \
        `undo` does not reverse them. `remote rename` and `remote remove` report `undoable: false` — a \
        later `undo` refuses to cross them (exit 6). `fetch <remote>` and `remote prune` are undoable.

        ### Clean up a branch before review

        ```sh
        switchyard reword --json HEAD~2 --message "Explain the parser change"
        switchyard drop --json HEAD~1
        switchyard reorder --json HEAD --before HEAD~2
        switchyard hunks --json --commit HEAD~1
        switchyard split --json HEAD~1 <hunk-id> --first "Add the parser" --second "Use it"
        switchyard absorb --json --dry-run
        ```

        Each rewrite is recorded in the app's journal, so the human can undo it. `reword`, `drop`, \
        `reorder`, `rebase-onto`, `split`, `absorb` and `commit --amend` return the journal entry \
        as `entryID`; \
        `switchyard rewrite-diff <entryID>` then shows what the rewrite changed, commit by commit. \
        `absorb --dry-run` reports where staged hunks would go without touching anything; run it \
        before `absorb`.

        ### When a command exits 8

        Exit 8 (`blocked_on_conflicts`) means the operation stopped with conflicts and is left in \
        progress — or, when the message says `refused: the index already holds conflicts`, that an \
        earlier operation's conflicts were already there and nothing was touched; the message names \
        that operation. Do not start another rewrite. Either list them and resolve the files yourself:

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

        `review` exits 0 on approve or amend and 7 on reject; `ask` exits 0 with the chosen option \
        (`optionIndex`, `optionText`) and 7 when the human declines. Both exit 10 when `--timeout` \
        expires, which is neither a yes nor a no.

        """
}
