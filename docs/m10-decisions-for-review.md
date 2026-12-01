# M10 decisions to discuss later

Brennan, 2026-11-30: *"Assume I will be AFK so do not stop to ask questions. Unblock yourself in
favor of making progress. We can rework as needed later. Note any decisions we can discuss later."*

Each entry: the issue, what was decided, why, and how to reverse it.

| Date | Issue | Decision | Why | To reverse |
|---|---|---|---|---|
| 2026-11-30 | #0606 | The selected-commit bubble shows subject, short id, author and refs; the **relative date is split into #0641**. | `CommitLogEntry` carries no date (`CommitLog.formatString` has no `%at`), and adding one is an engine change with its own tests. | Merge #0641 into #0606's scope before dispatch. |
| 2026-11-30 | #0606 | **Esc hides the bubble and keeps the selection**; the next selection shows it again. The bubble ignores clicks (`.allowsHitTesting(false)`) so the nodes it covers stay clickable. | Esc deselecting would also empty the Detail pane; a bubble that eats clicks hides the lanes to its right. #0615 lifts hit-testing for its buttons. | Make Esc set `selection = nil` in `BranchMapView`'s `.onKeyPress(.escape)`. |
| 2026-12-01 | #0613 | The toolbar Undo/Redo read the Edit menu's own `JournalMenuTarget`, so they can never disagree. | One source of truth. | Give the toolbar its own computed property in `ContentView`. |
| 2026-12-01 | #0613 | Disabled-reason order: nothing to undo → a step that can never be undone (push, remote rename/remove) → another operation running. | Most specific reason first. | Reorder the guards in `JournalMenu.undoDisabledReason`. |
| 2026-12-01 | #0613 | Toolbar Undo/Redo show title and icon, so they are wider than Fetch/Pull/Push. | The label *is* the feature ("Undo Fixup"). | Drop `.labelStyle(.titleAndIcon)`; the title becomes the tooltip. |
| 2026-12-01 | #0613 | After a push the button reads "Can’t Undo Push", disabled, with the reason as help. | Matches the Edit menu. | Show a plain disabled "Undo" in `JournalToolbarButtons`. |
| 2026-12-01 | #0613 | Undo/Redo sit between Open… and the network buttons. | Next to the actions they reverse. | Move the `ToolbarItemGroup` within `.toolbar`. |
| 2026-12-01 | #0622 | **Redo and explicit restore refuse too**, not only undo, when they would overwrite changes made after the last operation. | Brennan's rule is about the user's files, not the verb; a redo after an undo overwrites later edits the same way (measured). | Pass `discardingLaterChanges: true` from `JournalUndo.redo` to restore. |
| 2026-12-01 | #0622 | **Abort skips the check** (`ConflictHandoff.runAbort` passes `discardingLaterChanges: true`). | Abort's purpose is to throw the conflict's edits away, like `git merge --abort`. | Drop the argument in `ConflictHandoff.runAbort`; Abort then refuses after a partial resolution. |
| 2026-12-01 | #0622 | **"Later" is measured against a recorded outcome** — the worktree each operation left behind, captured after it runs and stored in the entry's anchor. Entries written before #0622 have none and are not checked. | Without it, undoing a stash pop or a hunk discard would refuse on the operation's own changes. Costs one more worktree capture per operation. | Remove `recordOutcome` calls; restore then never refuses. |
| 2026-12-01 | #0622 | **A staged-only change is not a "later change"**; a change is file content. `--force`-style `bypassGuard` does not skip the check. | Staging moves no content, and the guard is about refs. | Add the index to `laterChanges`, or key the check on `bypassGuard`. |
| 2026-12-01 | #0610 | The status line sits at the bottom of the History (map) pane, not across the whole window. | It is literally "under the map", and moves with the map when #0617 gives it the window. | Move `statusLine(summary:)` from `historyPane` to the end of `repositoryView`'s `VStack` in `ContentView`. |
| 2026-12-01 | #0610 | "Last: <operation>" names the entry Edit ▸ Undo would restore, so after an Undo it names the step before (or nothing). | One source with the Edit menu and toolbar; #0614 replaces the wording with "what happened · Undo". | Read the newest journal item instead in `StatusLine.lastOperation`. |
| 2026-12-01 | #0610 | Staged/unstaged/untracked counts move to the Uncommitted Changes row; the stash count is the sidebar's Stashes list itself (no numeral). | The row is the Commit badge until #0618; a stash count beside a list of the stashes is redundant. | Add a count to the `Section("Stashes")` header in `RepositorySidebarView`. |
| 2026-12-01 | #0610 | The running-action progress line (#0359) stays at the top of the window. | Out of scope; it is transient and has a Cancel button. | Move it into `StatusLineView`'s message slot. |
