# Switchyard

Switchyard is a SwiftUI macOS git client with an agent-facing CLI (`yard`), built so a coding agent
is a first-class user of the repository alongside a human. macOS only. This tracker covers the
whole repo: the `YardGit` engine, the `YardKit` package, the `yard` CLI, the app and its broker
agent, the generated agent skill, and the docs. The project is pre-implementation, so most issues
here are **implementation tasks derived from the milestones**, not bug reports — the format bends
accordingly (see "Task issues" below).

This file is the local guide for managing issues in this project. The companion Mac app (Issues.app) watches the `issues/` folder and renders the current state. Markdown files (and `project.json`) are the source of truth — there is no generated artifact or index to keep in sync.

The `# {Project Name}` heading above should match the `name` field in `issues/project.json`. `project.json` is the canonical source for the project's identity (name + repo URL); this guide is the workflow companion.

## Folder layout

```
issues/
├── project.json       # canonical project name + repo URL
├── Issues.md          # this file
├── 0001.md            # one file per issue
├── 0001/              # optional sibling folder for screenshots, crash logs, etc.
│   └── screenshot.png
├── 0002.md
└── …
```

## Project config (`project.json`)

A small JSON file naming the project and its repo. Two required fields:

```json
{
  "name": "{Project Name}",
  "url": "https://github.com/user/repo"
}
```

- `name` — the project's human-readable name. Match the heading at the top of this file.
- `url` — the project's canonical web URL (HTTPS form, not SSH). Typically a GitHub URL; GitLab, Bitbucket, etc. work too.

When the repo moves or renames, edit `project.json` directly. Don't infer the project's name from the parent folder path — `project.json` is authoritative.

## Status values

| File value | Display name | Meaning |
|---|---|---|
| `open` | Open | Filed but not yet started |
| `in-progress` | In Progress | Actively being worked on |
| `resolved` | Resolved | Work is done; awaiting user confirmation |
| `closed` | Closed | User has confirmed the fix |
| `wontfix` | Won't Fix | Acknowledged but won't be addressed |

Use the **file value** (lowercase, hyphenated) in the issue's metadata table. The Mac app converts to the display name when rendering.

## Critical rule: never close without explicit confirmation

The most important rule of this workflow: an issue must **never** be marked `resolved`, `closed`, or `wontfix` based on inference. Only when the user has said so in plain language. Specifically, do not infer resolution from:

- a code change you (or a subagent) just made
- a commit message
- the filing of a related issue
- the user saying "thanks, that looks better"

Leave status at `open` (or `in-progress` if work has started) until the user confirms in words like "close this", "this is fixed", "mark resolved", or "won't fix". When in doubt, ask.

The deliberate exception: a subagent that finishes a fix may set `resolved` (work-is-done-but-not-confirmed). It must not set `closed` — that's the user's call. This separation is the entire reason `resolved` and `closed` are different states.

## Git tracking

This project's choice on whether `issues/` is in git determines whether lifecycle events produce commits. Check on every operation:

```bash
git rev-parse --is-inside-work-tree 2>/dev/null   # is this a git repo?
git check-ignore -q issues/                        # exit 0 = ignored, 1 = tracked
```

- **Not a git repo, or `issues/` is ignored**: edit files only; never commit. The Mac app still tracks changes from the working copy.
- **`issues/` is tracked**: each lifecycle event below produces its own commit.

`issues/` **is tracked** in this project. Note that this project also uses a branch per issue — read
"Branching and merging" below before committing anything, because where a commit lands matters as
much as what it says.

| Event | Where | What's committed | Commit message |
|---|---|---|---|
| File a new issue | `main` | the new `NNNN.md` | `#NNNN <issue title>` |
| Edit project config | `main` | `project.json` only | `Update project config` |
| Round of implementation work | `issue/NNNN` | that round's code changes | `#NNNN round N: <what it did>` |
| Resolve — mark it done | `issue/NNNN` | markdown update (status, Closed, Commit, Branch, summary, work log) | `#NNNN Resolve: <title>` |
| Land it | `main` | everything, squashed | `#NNNN <issue title>` |
| Bail with notes | `issue/NNNN` | markdown only | `#NNNN Notes: <brief>` |
| User-confirmed close | `main` | markdown only | `#NNNN Close` |
| Won't fix | `main` | markdown only | `#NNNN Won't fix` |

Filing a batch of issues at once — seeding a backlog — is one commit, not one per issue. The
per-issue commit convention exists to record a lifecycle, and a backlog authored in a single pass
does not have one yet.

**Working-copy-only changes (no commit):**

- Setting status to `in-progress` at the start of work — transient; the resolve commit supersedes it.

**Which hash goes in the `**Commit**` row.** Under squash-merging, the work lands on `main` as a
single new commit whose hash cannot exist until after the merge — so it cannot be written into the
markdown that the merge is squashing. The row therefore records **the last code commit on
`issue/NNNN`**, and a `**Branch**` row records the branch. That hash is durable precisely because
**the branch is never deleted**. `main` answers "what changed for this issue"; the branch answers
"how did it go", and the metadata rows point at both.

## Issue file format

Each issue is `NNNN.md` (4-digit zero-padded) with this structure:

```markdown
# NNNN — Title

| | |
|---|---|
| **Status** | open |
| **Module** | <module name(s)> |
| **Platform** | iOS · macOS · iPadOS · All |
| **First seen** | YYYY-MM-DD |

## Description

What is wrong. Lead with the punchline — the first paragraph shows in the Mac app summary.

## Steps to reproduce

1. …
2. …

## Expected behavior

What should happen.

## Actual behavior

What actually happens.

## Attachments

![caption](NNNN/screenshot.png)

## Notes

Any additional context, guesses at root cause, related code locations.
```

### Task issues

Most issues in this project are implementation tasks rather than bug reports, so:

- A **`**Milestone**`** row is added to the metadata table (`M0`–`M5`, or `—` for cross-cutting
  work). Milestones are defined in `docs/switchyard-development-guide.md` §9 and are ordered:
  nothing in M1 starts before M0 lands.
- **`## Description`** says what to build and why it matters.
- **`## Expected behavior`** is the done-criteria checklist. An issue is not resolvable until every
  box is genuinely true — and per the verification rule below, "it compiles" is never one of them.
- **`## Steps to reproduce`** and **`## Actual behavior`** are omitted; they mean nothing for a task.
- **`## Notes`** carries dependencies (`Blocked by #NNNN`) and the authoritative doc section.

Real bugs found later use the standard bug shape with all sections.

### Sizing an issue for delegation

Two rules, both learned by watching #0010 and #0011 fail twice each while #0070 converged:

1. **Name the file.** An issue must say which file to create or edit, by path, in its first
   done-criterion. Every issue that converged named exactly one; every issue that failed named none.
   "Implement `yard status`" leaves the model to invent a file layout mid-round; "create
   `YardKit/Sources/yard/StatusCommand.swift`" does not.
2. **One deliverable per issue.** If the Expected behavior asks for a type *and* a renderer *and* a
   wiring step *and* a test harness, it is four issues. The failure signature is distinctive: the
   model gets partway into each piece and the watchdog fires, or it silently skips the same
   sub-criteria every round.

A useful check before dispatching: **could one person finish this in a single sitting without
deciding where anything goes?** If not, split it.

Prefer pure functions returning values over anything that prints — a function returning `String` can
be asserted against; one that writes to stdout needs a subprocess test, which is a separate issue.



### Work log

Every resolved issue ends with a `## Work log` section recording who did the work and what it cost:

**Cost is recorded per phase, not per issue.** There are three phases and only one of them is ever
free:

```markdown
## Work log

| Phase | Who | Cost |
|---|---|---|
| **Authoring** | Opus 5 | hosted |
| **Implementation** | Opus (low effort), Claude Code subagent | hosted |
| **Review** | Opus 5 | hosted |

| | |
|---|---|
| **Rounds** | 2 |
| **Wall time** | 14m |
```

**All three phases are hosted and all three cost money**, as of 2026-08-16. Writing an issue detailed
enough that implementation needs no further judgment is real work, and so is reading a diff and its
verification output against the done-criteria. Recording any of them as free would hide where the
spend actually goes.

**A `$0.00` implementation row means the round ran on the retired local model**, before 2026-08-16.
Those rows are historical and must not be edited to match the new shape — the tally in
`issues/ornith-tally.md` is what makes them meaningful. When a round is taken over by hand, the row
reads `Opus, hosted` and says so.

### Pricing and how to compute a cost

**Claude Opus 5: $5.00 per million input tokens, $25.00 per million output tokens.** Fable 5 is
$10.00 / $50.00. Local inference through LM Studio is $0.00 at any volume — that is the entire point
of the delegation.

Two figures are measurable in this harness and must be recorded as real numbers, not as `hosted`:

1. **Dispatcher subagents** report `subagent_tokens` on completion. That is a measured total.
2. **Local rounds** are $0.00, measured by definition.

`subagent_tokens` is a combined figure — the harness does not split input from output. Agentic
subagent work is heavily input-weighted (large tool results and re-read context dominate), so cost is
computed at an assumed **85% input / 15% output** split, which works out to **$8.00 per million
combined tokens**:

```
0.85 × $5.00  +  0.15 × $25.00  =  $4.25 + $3.75  =  $8.00 per MTok
```

**State the assumption inline wherever this rate is used** — write `≈$0.40 (50k tokens @ $8/MTok,
85/15 split assumed)`, never a bare `$0.40`. A number whose derivation is invisible is
indistinguishable from an invented one.

**Main-loop authoring and review are not per-issue metered** in this harness — there is no API key or
`ant` CLI available to call `count_tokens`, and the harness reports no per-turn usage. Record those
as `hosted — not separately metered` and leave it at that. That gap is tracked as its own issue;
it is a real limitation, not an excuse to guess.

**Never invent a number.** An estimate is acceptable only with its method and inputs stated beside
it; a figure with no derivation is not.

**Write measurements down in the turn they are reported.** `subagent_tokens` arrives once, in a
completion notification, and is unrecoverable afterwards. The running total lives in
`issues/cost-ledger.md` — append to it as figures arrive, then copy the per-issue number into the
work log. A measurement held only in conversation context is already lost.

**Rounds** is how many dispatches it took to converge, and it is the most useful number here: an
issue that took three rounds was underspecified when it was authored, which is feedback about the
authoring rather than about the model. **Wall time** matters because local inference trades money for
time, and that trade can only be judged with both numbers present.

### Format details that matter

- **Title separator** is an em-dash (U+2014, `—`), not a hyphen.
- **Metadata field rows** must keep the field name in `**bold**` exactly.
- **Dates** are `YYYY-MM-DD`.
- **Module** can list multiple modules separated by ` / ` (e.g. `BlueskyFeed / BlueskyDataStore`).
- **Platform** is `iOS`, `macOS`, `iPadOS`, `All`, or any other string. `All` is treated as matching every platform filter.
- When status moves to `resolved` or `closed`, add a `**Closed**` row with today's date. When the move to `resolved` is the result of a fix commit, also add a `**Commit**` row with the short hash of the last code commit on the issue branch, and a `**Branch**` row naming it (`issue/NNNN`). See "Which hash goes in the Commit row" above.
- Steps / Expected / Actual / Attachments / Notes are conventional but not all required — for design-refinement or feature-gap issues, Description alone is fine.

## Filing a new issue

1. Confirm `issues/project.json` exists. If missing, create it (see schema above) before filing the first issue — `name` should match this guide's heading; `url` is the project's canonical web URL (HTTPS, not SSH).
2. Find the highest existing `NNNN.md` and increment. Start at `0001` if the folder is empty. Skip past reserved high numbers (e.g. `8888`, `9999` for test issues).
3. Create `issues/NNNN.md` from the template.
4. Set status to `open`.
5. Use today's date for First seen.
6. Phrase the title as a single declarative sentence describing the bug, not a question or a fix description.
7. **If `issues/` is tracked by git**, commit the new file with message `#NNNN <issue title>` so the issue enters git history with its `open` status. If ignored, skip.

## Updating an issue

Edit the file in place. The Mac app picks up changes automatically — no follow-up command. Touch only the rows or sections that changed; don't reformat the rest.

When status moves to `resolved` or `closed`, add a `**Closed**` row with the date. When the move to `resolved` was driven by a fix commit, also add a `**Commit**` row with the short hash. For any move toward `resolved`, `closed`, or `wontfix`, the "Critical rule" near the top of this file applies — those transitions require explicit user confirmation, not inference.

## The implementation workflow: author → dispatch → review → re-dispatch

Implementation is delegated to **Opus at low effort** (`model: opus`, `effort: low`; Sonnet until
2026-11-30), dispatched as a **Claude Code subagent** working in the issue's own worktree. Rounds are billed, so a wasted round costs real budget rather than wall time.

**The local-model experiment ended 2026-08-16.** For nine days implementation ran on Ornith 1.0
35B-A3B under OpenCode through LM Studio at $0.00 a round, and what it bought was recorded honestly:
`docs/local-ai-workflow-log.md`, `docs/sonnet5-vs-ornith-coding-benchmarks.md` and
`issues/ornith-tally.md` are the record, and they stay. The finding that mattered is not about the
model — **issues that carried measured code converged in one round and issues written in prose did
not**, and that is still the standard, because a vague issue now wastes a billed round.

### Stage only what the commit owns — never `git add -A`

Filing #0127 with `git add -A` swept a concurrently-running planner's finished
`issues/0017.md` into it, along with `docs/test-baseline.txt`. The content survived and the history
was not rewritten, but the planning update it belonged to could only be recorded as an empty marker
commit.

Planners run in parallel in the primary checkout, and they take minutes. **`git add <the files this
commit is about>`**, always. A broad add is a race with every other agent working in the same tree.

The same applies to `git commit -a`.

### The four roles, set 2026-08-16, implementation revised 2026-11-30

| role | model | scope |
|---|---|---|
| **Planning** | **Opus**, default effort | Authors the issue down to the code — exact paths, exact signatures, the literal lines, measured before-and-after values |
| **Implementation** | **Opus, `effort: low`**, a Claude Code subagent | One issue, one round, in `../switchyard-NNNN`. Commits to its branch; does not merge and does not set status. |
| **Issue review** | **Opus**, default effort | Re-runs verification, runs mutations, reads every new test |
| **Milestone review** | **Opus**, default effort | Runs when a milestone's issues are all `resolved`; checks the guide §9 exit criteria, not individual issues |

Fable is out of the workflow entirely as of 2026-08-09, and the local model as of 2026-08-16. There
is no `--model` flag and no dispatch script: the orchestrator runs
`scripts/preflight-issue.sh NNNN`, creates the worktree, and spawns the subagent. `CLAUDE.md`,
"What the orchestrator owes the round", lists the guards that moved from the retired script onto
the orchestrator — the 3-round cap, the empty-suite-line rule, worktree cleanup.

**A hand finish is expected, not a failure.** Sixteen of twenty-four accepted rounds needed one under
the local model. Review, finish the last small thing by hand, and re-dispatch only when the *shape*
is wrong rather than the details.

**Dispatch through a subagent, not from the main loop.** A round produces a long transcript that is
worthless once the outcome is known. A subagent absorbs it and returns a short verdict, which is what
keeps the main context window small enough to keep authoring and reviewing well. This is the main
reason the workflow is shaped this way.

### The loop

0. **The primary checkout stays on `main`, always.** It is the one a human looks at, and it is where
   merged work becomes visible. Never switch it to an issue branch and never run a dispatch in it —
   doing so pins `main` and hides every finished issue behind whatever round is running.

   Every issue gets its own worktree:
   `git worktree add -b issue/NNNN ../switchyard-NNNN main`. This keeps `main` free so a finished
   issue can be merged immediately instead of queueing behind a running dispatch.
1. **Branch and push it empty, immediately**: `git push -u origin issue/NNNN`. A branch that exists
   only locally is invisible, and invisible work looks like no work.
2. **Author** the issue, or update it with review feedback in a `## Review` section.
3. **Dispatch**: run `scripts/preflight-issue.sh NNNN`, then spawn a low-effort Opus subagent pointed at the
   worktree. The round works only in `../switchyard-NNNN` and commits to `issue/NNNN` before it
   reports.
4. **Review** the diff and the pasted verification output — not the model's summary of them.
   **Re-run the verification yourself.** A round that pastes real command output can still be wrong
   about what the output means, and a well-written document is the easiest kind to under-review. On
   #0070 round 1 the model genuinely ran `git interpret-trailers`, and the document still asserted
   three false things about git — caught only because the dispatcher re-ran the checks independently
   rather than reading the prose and agreeing with it.
5. **Commit the round to the branch and push it.** Every round that produced something worth
   reading becomes a commit, including rounds later corrected — that history is the artifact. **Push
   after every round**, so progress is visible while it happens rather than only at the end.
6. **Accept** and merge (below) **or** write `## Review` feedback and go to step 3 with `--round N+1`.
7. **Merge and push the moment an issue resolves.** Do not batch merges. One issue landing on `main`
   is the unit of visible progress, and a queue of finished-but-unmerged branches reads exactly like
   no progress at all.
8. **Escalate** at round 4. The cap is not a suggestion.

```sh
# once, at the start — own worktree, pushed immediately
git worktree add -b issue/0012 ../switchyard-0012 main
cd ../switchyard-0012 && git push -u origin issue/0012

scripts/preflight-issue.sh 0012          # the only automated gate; exit 9 means fix the issue
# then spawn the low-effort Opus subagent against ../switchyard-0012 (round 1)

# the round commits its own work; the orchestrator reviews, then merges
git -C ../switchyard-0012 push
```

**And clean up after it lands:** `git worktree remove ../switchyard-0012` once the squash-merge is
pushed. Keep the branch forever; keep the worktree only while it is in use. 121 abandoned worktrees
holding 22 GB of `.build` is what the alternative looks like.

### Branching and merging

**One branch per issue: `issue/NNNN`. `main` is never worked on directly.**

The branch accumulates a commit per round, and **those commits are kept**. They are the record of
how the work actually went — what the model tried, what review sent back, what finally worked — and
that record is worth more later than a tidy history is now. Do not rebase them away.

**Merge back to `main` as a single squashed commit per issue:**

```sh
# from a worktree on main — never from the issue's own worktree
cd ../switchyard-main
git merge --squash issue/0012
git commit -m "#0012 <issue title>"     # one commit on main, per issue
git push origin main                    # immediately, not batched
git push origin issue/0012              # keep the branch — it is the artifact
```

Keep a dedicated `../switchyard-main` worktree checked out on `main` for exactly this. `main` must
never be the branch a dispatch is running on, or every finished issue waits for that round.

So `main` reads as one commit per issue, while `issue/NNNN` preserves the rounds behind it. **Do not
delete the branch after merging**, locally or on the remote. `git merge --squash` leaves no merge
ancestry, so the branch is the only place that history survives.

Reference the issue number in both the branch name and the squashed commit subject, so the three
records — `main`, the branch, and `issues/NNNN.md` — can always be lined up.

### Loop protection

The model has gotten stuck in loops. These guards were enforced by `dispatch-issue.sh`, which is
retired; **the orchestrator now owes every one of them** (`CLAUDE.md`, "What the orchestrator owes
the round") — the wall-clock limit becomes "a round with no `Test run with N tests` line failed":

- **Wall-clock timeout**, default 1800s, killed hard. There is no `timeout` binary on this Mac, so
  the script runs a watchdog itself.
- **Round cap of 3.** A fourth round requires `--force` and a reason. Three failed rounds means the
  issue is underspecified or too large — fix the issue, do not spend another round.
- **Clean-tree precondition**, so each round's diff is attributable to that round.
- **No-progress detection.** A run that exits successfully and changes nothing exits 7 and is a
  failed round. Never re-dispatch an unchanged prompt after a no-op — it will do the same thing.
- **The model is told to stop rather than retry** a failing action, and that a clear stop is a good
  outcome. Rewarding the report is how you avoid thrashing.

Logs land in `.switchyard-runs/NNNN-roundN.log`, which is gitignored.

### Why the implementer does not commit, branch, or resolve

The round leaves its changes on a branch the orchestrator created, committed to that branch and
nowhere else. Review decides what happens to them: commit the round to the branch as an artifact, or discard it with `git checkout .`
when it produced nothing worth keeping. A no-op round is discarded, not committed.

This keeps the critical rule at the top of this file intact — status moves are never inferred from a
code change — and it means the implementer cannot accidentally land work on `main`, squash away the
round history, or mark its own work done.

### When something costs time, log it

`docs/local-ai-workflow-log.md` records what went wrong standing this workflow up — process
mistakes, tooling traps, and local-model behaviour — plus a start-of-project checklist distilled from
them. **Append to it whenever something costs more than a few minutes to diagnose, or fails
silently.** Silent failures are the expensive ones: most entries in that file produced no error
message at all.

### AGENTS.md is the round's rulebook and it stands alone

It was written for a delegate that could not see `CLAUDE.md` — verified, not assumed: asked to state
the GitUp licensing rule with only `CLAUDE.md` present, that model answered `UNKNOWN`; with
`AGENTS.md` present it recited the rule correctly. A hosted subagent is not under that constraint,
but the property is kept on purpose, because the dispatch prompt names `AGENTS.md` and nothing
guarantees the round reads anything else.

So `AGENTS.md` duplicates the two non-negotiable rule sets — the GPL/MIT clean-room separation and
the code-signing prohibitions — inline rather than by reference, because a pointer is not reliable
enough when the failure mode is a legal problem or an account-wide certificate revocation.
**`CLAUDE.md` stays canonical; any change to those rules must be mirrored into `AGENTS.md` in the
same commit.**

### What is not delegated

Some work stays with a human or a hosted model, because the cost of getting it wrong is not a bug:

- **Anything touching the clean-room boundary** — #0015, #0025, #0027, #0060, #0075. A model that
  reaches for GitUp's source or fixtures creates a licensing problem that a code review will not
  reliably catch, since the output looks like ordinary Swift.
- **Anything touching signing, certificates, or archives.** Rule 2 in `AGENTS.md`.
- **The M0 spikes** (#0001–#0005). They are judgment and written findings, not code, and a wrong
  answer here mis-sequences the entire project.
- **Marking an issue `resolved`.** A delegated run reports what it did; verification is confirmed
  independently before status moves. The critical rule above is not delegable.

Good delegation targets are the opposite: self-contained, precisely specified, with done-criteria
that a test can settle. Most of M1's read commands qualify once #0006 lands.

## Resolving an issue: the mechanics

This is the detail behind steps 4–7 of "The loop" above. The roles there apply: low-effort Opus implements,
the reviewer owns everything below.

### Orchestrator: pick and dispatch

1. **Get the queue from a script, never by reading issue files** — reading every `NNNN.md` burns
   context on files the round will read again anyway:

   ```bash
   scripts/list-issues-by-milestone --open                          # this project's order, by milestone
   ~/.claude/skills/issues/scripts/list-issues.py full -n 0 --no-color \
     | awk '$2=="open" || $2=="in-progress"'                         # every candidate, by number
   ```

   Filter on the status *column* with `awk`; `grep open` also matches titles. **`in-progress`
   strays come first** — one with no round running is abandoned work, closer to done than anything
   `open`; read its `## Notes` / `## Work log` and resume there. Otherwise take the lowest-numbered
   `open` issue whose blockers (`Blocked by #NNNN`, a `Parent` umbrella's ordering) are resolved,
   **and whose Planning status says it is ready** — an M10 child filed from the design review is not
   ready until its Opus planning pass lands.
2. `git worktree add ../switchyard-NNNN -b issue/NNNN main`, then `preflight-issue.sh NNNN`.
   Never `git switch` in the primary checkout — it stays on `main` permanently.
3. Spawn a fresh **Opus subagent at `effort: low`** scoped to that worktree, which returns only the outcome — the
   diff summary, the verification output, and whether it converged. The subagent exists to absorb
   the round's transcript so it never reaches the reviewing context.
4. Review, then either land it or re-dispatch with feedback. Move to the next issue when done.

If the user names a specific issue ("fix 0046"), skip the picking step.

### Reviewer: verify → commit → resolve → land

1. **Orient in the project.** Read these in order, every time:
   - **`issues/Issues.md`** (this file) — status vocabulary, module conventions, build/verify command, commit conventions, project-specific rules. **Authoritative for issue-tracking workflow.**
   - **`CLAUDE.md`** at the repo root — project-wide guidance, code conventions, restricted areas, build/test commands. **Treat its instructions as binding.**
   - **`issues/NNNN.md`** — the issue in full, including attachments in `issues/NNNN/`.

   If the two project guides disagree, prefer `CLAUDE.md` for code/repo conventions and this file for issue-tracking specifics.

2. **Set status to `in-progress`** in the markdown — working copy only, no commit.
3. **Review the round's changes.** Read the diff and the verification output the run actually
   printed, not its summary of them. A run that reports success while `git diff` is empty, or that
   describes tests it cannot show output for, failed — send it back or take it over.
4. **Build *and* run the project's verification command, and confirm tests actually executed and passed.** This step is mandatory and cannot be shortcutted.

   - **Compilation is not verification.** "It builds" / "it compiles" / "no type errors" does not count. Tests must actually run — unit tests execute, UI tests run on a simulator, the app launches, whatever the project defines as proof. A green build with zero tests run is a failure of this step.
   - **If you wrote or modified tests as part of the fix, you MUST execute those specific tests and observe them pass.** Confirm the test names you added appear in the run output, the counts increased, and the result was success. A test that compiles but never ran proves nothing.
   - **Read the output, don't just check the exit code.** "0 tests run", "skipped", "no tests found", or a "build succeeded" line with no test summary are red flags even when the exit code is 0. iOS in particular will report `xcodebuild` success when no tests actually executed.
   - **If verification cannot be run in your environment** (no simulator, missing credentials, hardware required, sandbox), you have not verified the fix. Do not mark the issue `resolved` — bail per "When the subagent can't finish" below, naming the verification step you couldn't run.
   - **If the build was already failing before you started**, note it on the issue and bail — don't fix unrelated breakage.

5. **Commit the round to `issue/NNNN`.** Stage *only the code changes* (not the issue markdown yet).
   The message starts with `#NNNN` and a short, declarative title — pick the verb that actually fits
   (`Fix`, `Add`, `Refactor`, `Update`, `Remove`); not every issue is a bug fix. For an intermediate
   round, say which round it was. Leave a blank line after the title, then a paragraph of details:

   ```
   #0046 round 2: wire avatar tap to profile navigation

   Round 1 threaded the DID through the cell but never connected the
   gesture. This adds the NavigationLink and the onTapGesture binding.
   ```

   These per-round commits stay on the branch permanently. Do not rebase or amend them tidy — the
   sequence is the record of how the work went, which is the whole reason the branch is kept.

6. **Capture the commit hash** with `git rev-parse --short HEAD`. This is the last code commit on the
   branch, and it is what the `**Commit**` row records — not a hash on `main`, which will not exist
   until after the squash.

7. **Update the issue markdown** to mark it resolved. **Precondition:** step 4 actually executed and passed. If it didn't, bail — don't resolve.

   - Change Status to `resolved`.
   - Add a `**Closed**` row with today's date.
   - Add a `**Commit**` row with the short hash from step 6.
   - Add a `**Branch**` row naming `issue/NNNN`.

   Then add a structured summary in this order so the issue becomes a primary-source record:

   - **`## Root cause`** — what was actually wrong (often different from the original report).
   - **`## Fix`** — the approach taken.
   - **`## Verification`** — the exact command(s) run and what was observed (e.g. "`xcodebuild test -scheme MyAppUITests` — 14 tests passed including the 3 new tests in `ReplyButtonUITests`"). If new tests were added, name them and confirm they ran. Mandatory — this is the audit trail that distinguishes "verified" from "compiled and hoped".
   - **`## Files changed`** — bulleted list, one bullet per file, with a short note describing what changed in each.
   - **`## Gotchas`** *(optional)* — surprises, dead ends, non-obvious behavior, or anything a future engineer working on similar code should know. Skip if nothing is notable. Be specific — these notes accumulate across issues and feed future "common pitfalls" docs.
   - **`## Work log`** — agent, model, token cost, wall time. See "Work log" above. Local runs record `$0.00`.

8. **Make the resolution commit, still on `issue/NNNN`.** Stage `issues/NNNN.md` and commit with
   message `#NNNN Resolve: <title>`. The body notes which code commit it pairs with (the hash from
   step 6).

9. **Land it on `main` as one squashed commit**, then push both:

   ```sh
   git switch main
   git merge --squash issue/0046
   git commit -m "#0046 <issue title>"
   git push origin main
   git push origin issue/0046      # keep the branch — it is the artifact
   ```

   **Never delete the branch.** `git merge --squash` records no merge ancestry, so once the branch is
   gone the round history is unrecoverable and the `**Commit**` row points at nothing.

Status flow: `open` → `in-progress` → `resolved`. **Never set `closed`** — the user does that after verifying the fix.

### The scripts, and which failure each one exists to prevent

Every one of these was written after a specific round was lost. Run them; do not reimplement their
checks by hand.

| script | when | what it prevents |
|---|---|---|
| `scripts/new-issue.sh "<title>"` | filing anything | allocating a number that a **resolved** issue already owns, and clobbering it with a `>` redirect. It allocates over every `NNNN.md` below 8000 and refuses an existing path. Body on stdin. |
| `scripts/set-issue-status.sh NNNN <status>` | claiming and releasing | an invalid status value, and setting `closed`, which is Brennan's alone. Valid: `open`, `in-progress`, `resolved`, `wontfix`. |
| `scripts/preflight-issue.sh NNNN` | **before every dispatch**, and it is now the only automated gate | the authoring defects that have each cost at least one round — a file named inside an executable target, a scratch path outside the worktree, no source file named, no verification command or baseline count, a dependency on a branch that does not exist, delegated discovery, an unclaimed issue, a `@Test` name that already exists, and a primary checkout that is not on `main`. |
| `scripts/list-issues-by-milestone` | working a milestone goal | guessing at progress. Prints each milestone's completion percentage plus its open / in-progress counts, which is the goal's whole state. `-m M2` for one milestone, `--open` to hide finished work. |
| `scripts/check-tests-assert.sh` | reviewing every round | tests that cannot fail: no assertion macro, a `guard case … else { continue }` that skips silently, `#expect(true)`, a bare `return` in a `@Test`, a hand-written `allCases`, and `ORPHANTEST` — a test file outside every declared target path, which SwiftPM never compiles while the suite stays green. |

**`check-tests-assert.sh` and `preflight-issue.sh` are necessary and not sufficient.** Neither can see
an assertion whose predicate is structurally unsatisfiable, or one that is true for a second, wrong
reason. Only mutation catches those — break the thing the assertion guards and confirm it fails. Every
rejected round in this project had a green suite.

### When each kind of test runs

**Brennan, 2026-12-01:** long-running tests and UI test automation run at the **end of a
milestone**; fast tests run when an issue is reviewed. Every script prints a one-line verdict and
returns an exit code, so a log never lands in an agent's context.

| when | what | command | pass means |
|---|---|---|---|
| **Implementation round** | build + package suite | `scripts/test.sh` | exit 0, `PASS: N tests in 6 runs` |
| **Issue review** | package suite **twice**, one mutation, read every new test | `scripts/test.sh` (×2), `scripts/test.sh --filter <Suite>` on the mutant copy | exit 0 twice; the mutant run exits 1 |
| **Issue review, when the issue changes app code** | unsigned compile of the app and the UI-test target, so the spike at least builds | `scripts/build.sh` | exit 0 |
| **After every squash to `main`** | package suite once | `scripts/test.sh` | exit 0 |
| **Milestone end** | every VM spike in Light and Dark, both groups and each issue's own, plus the screenshot tour | `scripts/ui-test.sh` (no selector = all), `scripts/ui-test.sh map`, `… history`, `scripts/screenshot-tour-vm.sh` | exit 0; failures become ordinary issues fixed forward |

- **Planners still write and, when the VM is free, run the issue's spike** — it is how a plan is
  measured. A spike that could not run is marked "VM spike written but not yet run" and runs at
  milestone end.
- **An issue is `resolved` when it is merged and its fast tests pass.** The milestone-end VM run is
  what closes the milestone; a spike that fails there files a new issue.
- **A milestone-end VM failure is a signal, not just a bug** (Brennan, 2026-12-01). Each one is filed as
  an issue whose deliverable includes **a fast unit test that fails on the regression** — reproduce it
  below the UI. If it can't be reproduced without the UI, that is the second signal: the view is too
  tightly coupled to the action it directs, so the fix first moves that logic into a pure, unit-tested
  type the view calls, then guards it. The VM spike stays as the end-to-end check, not the only one.
- **Read the verdict line, not a log.** `scripts/test.sh` exits 2 when no `Test run with` line
  appeared — nothing ran, which is a failure (#0157, #0180). `scripts/ui-test.sh` exits 2 when a
  selector matched no spike (a label word filters nothing yet the raw runner prints SUCCEEDED) and
  75 when the host never had the disk/memory. Open the log only on a failure.


**Read `CLAUDE.md` at the repo root first — its code-signing rules are binding and non-negotiable.**
Never pass `-allowProvisioningUpdates`, never touch certificates or keychains, and stop rather than
retry on any signing stop-word.

```sh
# Package tests — the primary suite. Touches no signing assets, so prefer it.
cd YardKit && swift build && swift test

# App unit tests. UI tests never run on the host — see the VM line below.
xcodebuild -project Switchyard.xcodeproj -scheme Switchyard \
  -destination 'platform=macOS' -only-testing:SwitchyardTests test

# Unsigned compile check
xcodebuild build -project Switchyard.xcodeproj -scheme Switchyard \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO -quiet
```

```sh
# Quiet wrappers — one verdict line and an exit code; logs in build/logs/
scripts/test.sh                 # package build + suite (exit 0 pass, 1 fail, 2 nothing ran)
scripts/build.sh                # unsigned app + UI-test target compile (3 = signing stop-word)
scripts/ui-test.sh <selector>   # VM UI tests, milestone end (75 = host short of resources)
```

**Running the scripts — what counts as a pass:**

- **Run in the foreground.** A round that backgrounds `swift test` and waits for a notification ends
  its turn before the answer arrives (#0163, #0240). Two suites at once go inside one foreground
  command: `( cd other && swift test > A.log 2>&1 ) & swift test > B.log 2>&1; wait`.
- **Paste the `Test run with N tests` line**, and every `✘ Test` line, not only the summary (#0528).
  No such line means the round failed, whatever the exit code — #0157 and #0180 shipped code that did
  not compile behind an empty capture.
- **New tests must appear by name in the run output** and the count must rise by that many. A test
  that compiled but never ran proves nothing; `scripts/check-tests-assert.sh` catches tests that
  cannot fail.
- **The VM run must print `RESULT: TEST SUCCEEDED`**; before it, `tart list | grep
  switchyard-uitest-[0-9p]` must be empty, and a fresh worktree needs `build/` to exist.
- **Review runs the full suite twice on the merged result** — `git merge main` into the branch, suite
  twice, squash, then once more on `main`. One green run under seventy parallel suites is a sample,
  not proof (#0214, #0229).
- **Never assert wall-clock elapsed time** in a test, and never run `swift test` in a checkout
  another agent is building in — they share `.build`.

Project-specific verification rules:

- **Engine work must be verified against both ref formats.** Fixture repos are built with the
  default format *and* `git init --ref-format=reftable`. A test suite that only ran against one has
  not verified the fix.
- **Journal work must be verified by a real round trip** — mutate, undo, assert the repository is
  byte-identical to the pre-state including refs, index, and worktree. Not by reading the code.
- **XPC work cannot be verified by unit tests alone.** Use the manual verification script (#0054)
  and say in `## Verification` which scenarios were exercised.

### When an issue can't be finished

If the work is out of scope, the build won't pass after reasonable effort, or three rounds have not
converged:

1. **Commit whatever is worth keeping to `issue/NNNN`**, or discard it if it is not. Do not leave
   half-done work uncommitted in the tree — the next dispatch will refuse to start on a dirty tree.
2. **Revert status to `open`** so the issue goes back into the queue.
3. **Add a `## Notes` section** describing what was tried, why work stopped, and what you'd try next.
   Be specific: which rounds, what failed each time, what the next author should change about the
   issue itself.
4. **Commit the markdown** on the branch with message `#NNNN Notes: <one-line bail summary>`.
5. **Leave the branch in place, unmerged.** It is the record of the attempt, and it is where the next
   attempt starts.

Three failed rounds is information about the issue, not just about the model. Rewrite it with more
specific guidance or split it before dispatching again — re-dispatching an unchanged issue produces
an unchanged result.

Never use `wontfix` or `closed` to escape a stuck issue.

## Attachments

Screenshots, crash logs, console output, sample data, etc. live in a sibling folder `issues/NNNN/`. Reference them with paths *relative to the issue's `.md` file* — that means the folder prefix `NNNN/` is part of the link target. The bytes that ship are `1335/screenshot.png`, not `screenshot.png` and not `issues/1335/screenshot.png`.

```
issues/1335.md           ← the markdown that contains the link
issues/1335/screenshot.png   ← the file being linked

# inside 1335.md the link reads:
![caption](1335/screenshot.png)
```

Concrete example with both image and video attachments:

```markdown
## Attachments

![Reply button does nothing when tapped](1335/screenshot.png)
![Crash log](1335/crash.log)
[![Sidebar resize jitter](1335/sidebar-resize-jitter.poster.png)](1335/sidebar-resize-jitter.mov)
```

### Videos (`.mov`, `.mp4`, etc.)

Videos can't be embedded as `![…](…)` — markdown renderers treat that as an `<img>` and a `.mov` won't load. Instead, generate a poster frame with `qlmanage` and emit an image-inside-a-link (shown in the example above). Quick recipe — copy the video into `issues/NNNN/` first, then:

```bash
qlmanage -t -s 1280 -o issues/NNNN issues/NNNN/<basename>.<ext>
mv issues/NNNN/<basename>.<ext>.png issues/NNNN/<basename>.poster.png
```

`qlmanage` ships with macOS — no install. It reliably produces posters for AVFoundation-supported formats: `.mov`, `.mp4`, `.m4v`, `.qt`. For `.avi` it usually works; for `.mkv` and `.webm` it generally fails on stock macOS unless a third-party Quick Look generator is installed. If the rename step doesn't produce the `.poster.png`, fall back to the plain `![alt](NNNN/file.mov)` form with a `<!-- poster generation failed -->` HTML comment in the Attachments section. Don't apply the link wrapper to plain images, and don't generate posters for animated GIFs.

### macOS screenshot / screen recording filename gotcha

macOS Screenshot and Screen Recording filenames both use a **narrow no-break space** (U+202F) before AM/PM, visually identical to a regular space. A literal `cp` of the quoted filename will fail with "No such file or directory". Use a glob to skip past it:

```bash
mkdir -p issues/NNNN
cp ~/Desktop/Screenshot\ YYYY-MM-DD\ at\ H.MM.SS*PM.png issues/NNNN/screenshot.png
cp ~/Desktop/Screen\ Recording\ YYYY-MM-DD\ at\ H.MM.SS*PM.mov issues/NNNN/recording.mov
```

The `*` matches the U+202F. Substitute the actual timestamp; if you don't know which file the user means, list `~/Desktop/Screenshot*` or `~/Desktop/Screen\ Recording*` by mtime and pick the most recent.

## Module conventions for this project

| Module | Covers |
|---|---|
| `YardGit` | The engine: object model, DAG, index, diff, journal, worktree context, `GitProcess` |
| `YardKit` | Shared package library: XPC protocols, message types, `ServiceNames`, `CLIInstaller` |
| `yard` | The CLI executable: command surface, JSON contract, exit codes |
| `Switchyard` | The macOS app target: SwiftUI views, `AppXPCServer`, registration, menu actions |
| `BrokerAgent` | The launch-agent bootstrap broker |
| `Skill` | The generated agent skill and its per-client packaging |
| `Docs` | Design documents and findings under `docs/` |
| `Build` | Xcode project structure, run-script phases, release scripting |

Platform is `macOS` for everything in this project.

## Licensing rule that applies to every issue

GitUp (`../GitUp`, relative to the repo root) is **GPLv3**; Switchyard is **MIT**. Never copy GitUp
source, in any language, including line-by-line Objective-C to Swift translation, and never copy its
test fixtures. Read it to understand a problem, then close it and write your own. RemoteControl
(`../../RemoteControl`) is MIT by the same author and *may* be copied freely. Full rules in
`CLAUDE.md` and `docs/switchyard-development-guide.md` §2.
