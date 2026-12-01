# M10 decisions to discuss later

Brennan, 2026-11-30: *"Assume I will be AFK so do not stop to ask questions. Unblock yourself in
favor of making progress. We can rework as needed later. Note any decisions we can discuss later."*

Each entry: the issue, what was decided, why, and how to reverse it.

| Date | Issue | Decision | Why | To reverse |
|---|---|---|---|---|
| 2026-11-30 | #0606 | The selected-commit bubble shows subject, short id, author and refs; the **relative date is split into #0641**. | `CommitLogEntry` carries no date (`CommitLog.formatString` has no `%at`), and adding one is an engine change with its own tests. | Merge #0641 into #0606's scope before dispatch. |
| 2026-11-30 | #0606 | **Esc hides the bubble and keeps the selection**; the next selection shows it again. The bubble ignores clicks (`.allowsHitTesting(false)`) so the nodes it covers stay clickable. | Esc deselecting would also empty the Detail pane; a bubble that eats clicks hides the lanes to its right. #0615 lifts hit-testing for its buttons. | Make Esc set `selection = nil` in `BranchMapView`'s `.onKeyPress(.escape)`. |
