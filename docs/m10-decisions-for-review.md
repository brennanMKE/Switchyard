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
