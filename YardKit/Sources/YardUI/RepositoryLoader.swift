// RepositoryLoader.swift

import Foundation
import YardGit

/// A repository's `whereAmI` state and worktree status, loaded together so a
/// view has one snapshot to render instead of two independently-arriving
/// values (#0339).
///
/// `nonisolated`: `YardUI`'s default isolation makes an unannotated type's
/// initialiser `@MainActor`, which the `@concurrent` loader below — running
/// off the main actor — cannot call. This is a plain immutable value type,
/// so `nonisolated` is correct regardless of the isolation default.
public nonisolated struct RepositorySummary: Sendable {
    public let whereAmI: WhereAmI
    public let status: WorktreeStatus

    public init(whereAmI: WhereAmI, status: WorktreeStatus) {
        self.whereAmI = whereAmI
        self.status = status
    }
}

/// Loads `whereAmI` and `gitStatus` for the repository at `path`.
///
/// `YardUI` sets `.defaultIsolation(MainActor.self)` (`Package.swift`), which
/// makes every unannotated declaration in this target implicitly
/// `@MainActor` — including free functions. Both engine calls go through the
/// non-blocking async `GitProcess` path (#0344), so no cooperative-pool
/// thread is held while `git` runs; `@concurrent` additionally keeps the
/// parsing work off the main actor. Callers `await` it from the main actor
/// and get control back there once it returns, so assigning the result to
/// `@State` needs no further hop.
///
/// - Throws: `WorktreeContext.Error.notARepository` when `path` is not
///   inside a git repository (#0140) — callers must show that error, not an
///   empty list (guide §9 M1 criterion 3).
@concurrent
public func loadRepositorySummary(at path: String) async throws -> RepositorySummary {
    let info = try await whereAmI(path: path)
    let status = try await gitStatus(at: path)
    return RepositorySummary(whereAmI: info, status: status)
}

/// How many commits the History pane loads (#0405). Shared by
/// `loadCommitHistory` and `loadCommitGraph` so the two collections always
/// cover the same commits. 5,000 loads all of a 2,000-commit repository in
/// about 0.04 s and costs about 0.1 s on git/git (measured 2026-09-22).
public nonisolated let historyLoadLimit = 5_000

/// Loads the most recent commits reachable from `HEAD`, every local branch,
/// and every remote-tracking branch at `path`, in topological order, for the
/// History pane (#0340, #0364).
///
/// `["--topo-order", "-100", "HEAD", "--branches", "--remotes"]`: `-100` is a
/// placeholder bound for paging, not a decision — an unbounded `git log` on a
/// large repository is the first thing that would make this window feel
/// broken. `--branches --remotes` widen the walk past `HEAD` (#0364: on a
/// squash-merge workflow a `HEAD`-only walk is a straight line no matter how
/// the gutter draws), and `--topo-order` matches `loadCommitGraph` below so
/// the two collections the History pane joins by oid agree row for row
/// (#0364 measured the mismatch the default order produced). Tags are
/// deliberately not walked: `--tags` would open lanes for old release tags.
///
/// `YardUI` sets `.defaultIsolation(MainActor.self)` (`Package.swift`), so
/// this needs `@concurrent` for the same reason `loadRepositorySummary`
/// above does: `CommitLog.run` shells out to `git` through the non-blocking
/// async `GitProcess` path (#0344), and `@concurrent` keeps the call — and
/// its parsing — off the main actor regardless of the caller's isolation;
/// callers `await` it from the main actor and get control back there once
/// it returns.
@concurrent
public func loadCommitHistory(at path: String) async throws -> [CommitLogEntry] {
    try await CommitLog.run(
        path: path,
        rangeArguments: ["--topo-order", "-\(historyLoadLimit)", "HEAD", "--branches", "--remotes"])
}

/// Loads the lane-assigned commit graph for the History pane's lane gutter
/// (#0052).
///
/// Bounded by `historyLoadLimit` (#0405), the same bound `loadCommitHistory`
/// above applies, and started from `["HEAD", "--branches",
/// "--remotes"]`, the same refs `loadCommitHistory` walks, in the same
/// `--topo-order` `graphRowsArguments` pins (#0364), so the two collections
/// cover the same commits in the same order. Tags are deliberately not
/// walked: `--tags` would open lanes for old release tags.
/// `CommitHistoryView` joins them by `oid`; a commit with no matching
/// `GraphRow` renders without a gutter rather than crashing or shifting the
/// row, since the two calls are independent reads.
///
/// `YardUI` sets `.defaultIsolation(MainActor.self)` (`Package.swift`), so
/// this needs `@concurrent` for the same reason `loadRepositorySummary`,
/// `loadCommitHistory` and `loadCommitDiff` above do: `graphRows` shells out
/// to `git` through the non-blocking async `GitProcess` path (#0344), and
/// `@concurrent` keeps the call — and its parsing — off the main actor
/// regardless of the caller's isolation; callers `await` it from the main
/// actor and get control back there once it returns.
///
/// `GraphRow` is declared in `YardGit`, which does not set `YardUI`'s
/// default isolation, so it is already a `nonisolated` `Sendable` value type
/// and needs no wrapper type here -- same reasoning as `loadCommitDiff`
/// above for `FileDiff`/`Hunk`.
@concurrent
public func loadCommitGraph(at path: String) async throws -> [GraphRow] {
    try await graphRows(at: path, limit: historyLoadLimit, revisions: ["HEAD", "--branches", "--remotes"])
}

/// Loads the diff `revision` introduced, for the Detail pane's commit view
/// (#0082).
///
/// `YardUI` sets `.defaultIsolation(MainActor.self)` (`Package.swift`), so
/// this needs `@concurrent` for the same reason `loadRepositorySummary` and
/// `loadCommitHistory` above do: `commitDiff` shells out to `git` through
/// the non-blocking async `GitProcess` path (#0344), and `@concurrent` keeps
/// the call — and its parsing — off the main actor regardless of the
/// caller's isolation; callers `await` it from the main actor and get
/// control back there once it returns.
///
/// `FileDiff` and `Hunk` are declared in `YardGit`, which does not set
/// `YardUI`'s default isolation, so they are already `nonisolated`
/// `Sendable` value types and need no wrapper type here — unlike
/// `RepositorySummary` above, which is declared in this target.
///
/// A merge commit gets its **first-parent** diff (#0577, guide §11): what
/// the merge brought into the branch it was made on. The combined `--cc`
/// diff `commitDiff` defaults to is empty for every clean merge, which is
/// how a merge of a branch that added a file read as "no file change".
///
/// #0540: drawn with `options` (guide §11 decision 42).
@concurrent
public func loadCommitDiff(
    at path: String, revision: String, options: DiffOptions = .standard
) async throws -> [FileDiff] {
    try await commitDiff(at: path, revision: revision, options: options, merges: .firstParent)
}

/// A repository's refs and worktree list, loaded together for the Sidebar
/// pane (#0081).
///
/// `nonisolated`: same reasoning as `RepositorySummary` above -- a plain
/// immutable value type declared in this target would otherwise pick up
/// `YardUI`'s `.defaultIsolation(MainActor.self)`, and `loadRepositorySidebar`
/// below, running `@concurrent`, cannot call a `@MainActor` initialiser.
///
/// `currentWorktreePath` is `WorktreeContext.topLevel` for the opened path,
/// not the raw `path` argument: both `git worktree list --porcelain`'s
/// `worktree` field and `git rev-parse --show-toplevel` report git's
/// canonicalized (`realpath(3)`-resolved) form, so comparing the two
/// directly finds the opened worktree even when the caller passed a path
/// containing a symlink. Comparing against the raw argument would miss that
/// case.
public nonisolated struct RepositorySidebarSummary: Sendable {
    public let refs: RefSnapshot
    public let worktrees: [WorktreeEntry]
    public let currentWorktreePath: String?

    /// #0065: what git's rerere has recorded — whether `rerere.enabled` is
    /// set and one entry per rr-cache conflict id. Defaults to the empty,
    /// disabled shape so existing callers (and previews) still compile.
    public var rerere: Rerere.Status

    /// #0428: the default branch and every branch tip's commit date, for the
    /// branch map's root lane and recency filter (guide §11 decision 29).
    /// `nil` when the read failed: the map then roots at `main` or `HEAD`
    /// and filters nothing, rather than the sidebar failing to load.
    public var branchTips: BranchTipDates.Report?

    /// #0495: every stash, `stash@{0}` first (guide §11 decision 36).
    /// Empty by default so existing callers (and previews) still compile.
    public var stashes: [Stash.Item]

    /// #0530: every configured remote with its URLs (guide §11 decision
    /// 41). Empty by default so existing callers (and previews) still
    /// compile.
    public var remotes: [RemoteConfig.Remote]

    public init(
        refs: RefSnapshot, worktrees: [WorktreeEntry], currentWorktreePath: String?,
        rerere: Rerere.Status = Rerere.Status(enabled: false, entries: []),
        branchTips: BranchTipDates.Report? = nil,
        stashes: [Stash.Item] = [],
        remotes: [RemoteConfig.Remote] = []
    ) {
        self.refs = refs
        self.worktrees = worktrees
        self.currentWorktreePath = currentWorktreePath
        self.rerere = rerere
        self.branchTips = branchTips
        self.stashes = stashes
        self.remotes = remotes
    }
}

/// Loads the ref snapshot, worktree list, and rerere record for the
/// repository at `path`, for the Sidebar pane (#0081, #0065).
///
/// `YardUI` sets `.defaultIsolation(MainActor.self)` (`Package.swift`), so
/// this needs `@concurrent` for the same reason `loadRepositorySummary`,
/// `loadCommitHistory` and `loadCommitDiff` above do: `WorktreeContext.resolve`,
/// `RefSnapshot.capture`, `worktreeList` and `Rerere.status` all shell out to
/// `git` — the last through the engine's synchronous read — and `@concurrent`
/// keeps the calls — and their parsing — off the main actor regardless of
/// the caller's isolation; callers `await` it from the main actor and get
/// control back there once it returns.
///
/// `Rerere.status` throws on damaged rerere state (a malformed MERGE_RR, a
/// foreign rr-cache directory) rather than reading it as empty, and that
/// throw propagates: the Sidebar pane is one load, and a section that
/// silently vanished would hide exactly the repository damage the typed
/// error reports — the same all-or-nothing the other sections' reads
/// already have.
///
/// `RefSnapshot.capture` already excludes `refs/switchyard/*`
/// (`RefSnapshot.switchyardNamespace`, `RefSnapshot.swift:166`) -- the
/// journal's own ref namespace never reaches this summary, and
/// `RepositorySidebarViewFixtureTests` asserts that against a real anchor
/// ref rather than trusting the filter silently.
@concurrent
public func loadRepositorySidebar(at path: String) async throws -> RepositorySidebarSummary {
    let context = try await WorktreeContext.resolve(path: path)
    let refs = try await RefSnapshot.capture(in: context)
    let worktrees = try await worktreeList(path: path)
    let rerere = try Rerere.status(at: path)
    // #0428: `try?` on purpose -- the map's inputs are a refinement, and a
    // failed read must not take the sidebar down with it.
    let branchTips = try? await BranchTipDates.read(at: path)
    // #0495: the stash list throws like the other sections' reads: a list
    // that silently came back empty would hide stashes Undo can drop.
    let stashes = try await Stash.list(at: path)
    // #0530: `try?` like the tip dates: a failed read shows no remote rows
    // (the remote-tracking branches still list) rather than no sidebar.
    let remotes = (try? await RemoteConfig.list(at: path)) ?? []
    return RepositorySidebarSummary(
        refs: refs, worktrees: worktrees, currentWorktreePath: context.topLevel, rerere: rerere,
        branchTips: branchTips, stashes: stashes, remotes: remotes)
}

/// Loads one recorded rerere resolution — the cached conflict preimage, the
/// resolved postimage, and the unified diff between them — for the Detail
/// pane's rerere view (#0065). `Rerere.resolution(for:)` is file reads only;
/// `@concurrent` keeps them and the diff computation off the main actor,
/// the same reason every loader above carries it.
///
/// - Throws: `RerereError.noRecordedResolution` when `conflictID` names no
///   recorded resolution (the sidebar only offers recorded entries, so a
///   throw here means the repository changed under the selection).
@concurrent
public func loadRerereResolution(
    at path: String, conflictID: String
) async throws -> Rerere.Resolution {
    try Rerere.resolution(for: conflictID, at: path)
}

/// Forgets the recorded resolution(s) for `paths` — `git rerere forget
/// <path>…` (#0065), the one mutating rerere call the app surface has. The
/// engine call is synchronous (two `Rerere.status` reads bracket the
/// subprocess); `@concurrent` keeps all of it off the main actor while the
/// UI awaits.
///
/// - Throws: `RerereForgetError.nothingRecorded` when no named path had a
///   recorded resolution — git's silent no-op, refused.
@concurrent
@discardableResult
public func forgetRerereResolution(
    at path: String, _ paths: [String]
) async throws -> RerereForgetOutcome {
    try rerereForget(at: path, paths)
}

/// Runs the split the Split sheet composed (#0375): the change `hunkID`
/// names becomes the new, older first commit and every other hunk stays in
/// the second; `first`/`second` of `nil` keep the commit's original
/// message, which is what the sheet passes for an unedited editor. The
/// whole rewrite — both halves, the descendant replay and the ref move —
/// is one `JournalCheckpoint.around(operation: "split")` inside
/// `Split.run`, so `yard undo` reverses it as a single step.
///
/// `Split.run` is synchronous and blocks in git subprocesses;
/// `@concurrent` keeps all of it off the main actor while the UI awaits —
/// the same reason `forgetRerereResolution` above carries it.
///
/// - Throws: `SplitError` for every typed refusal and mid-run failure
///   (unknown or stale `hunkID`, fewer than two hunks, a commit off the
///   ref `HEAD` names, conflicts, a signing failure), or
///   `GitProcess.Failure` for anything else.
@concurrent
public func splitCommit(
    at path: String,
    commit: String,
    hunkID: String,
    first: String?,
    second: String?
) async throws -> Split.Result {
    try Split.run(commit: commit, hunkID: hunkID, first: first, second: second, at: path)
}

/// Loads the journal listing for the repository at `path` (#0393): every
/// anchored entry oldest-first and the calling worktree's chain state,
/// which the Edit menu's Undo and Redo titles and enabled flags read.
///
/// `YardUI` sets `.defaultIsolation(MainActor.self)` (`Package.swift`), so
/// this needs `@concurrent` for the same reason `forgetRerereResolution`
/// above does: `WorktreeContext.resolve` and `JournalList.list` both shell
/// out to git, and `@concurrent` keeps them — and the metadata decoding —
/// off the main actor while the UI awaits.
@concurrent
public func loadJournalListing(at path: String) async throws -> JournalList.Listing {
    let context = try await WorktreeContext.resolve(path: path)
    return try JournalList.list(in: context)
}

/// Undoes `steps` journal steps at `path` (#0393; #0623 adds `steps`) — Edit ▸ Undo. `JournalUndo.undo`
/// is synchronous and blocks in git subprocesses; `@concurrent` keeps all of
/// it off the main actor while the UI awaits — the same reason
/// `forgetRerereResolution` above carries it.
///
/// - Throws: `JournalUndo.Error.nothingToUndo` when the chain has no step
///   left — the menu disables, so a throw here means the journal moved under
///   it — or `GitProcess.Failure` for anything else.
@concurrent
@discardableResult
public func undoJournal(
    at path: String, steps: Int = 1, stashingLaterChanges stashMessage: String? = nil
) async throws -> [JournalRestore.Report] {
    let context = try await WorktreeContext.resolve(path: path)
    // #0623: the toolbar list's "Undo N steps" is one walk under one lock;
    // `JournalUndo` plans every step before it writes any. #0650: Stash &
    // Undo passes the stash's message; the engine stashes inside the walk.
    return try JournalUndo.undo(steps: steps, stashingLaterChanges: stashMessage, in: context)
}

/// #0624: what undoing from `firstStep` back to `finalStep`'s entry would
/// change at `path` — read-only; the "Undo X will…" popover's contents.
/// `@concurrent` for the same reason as `undoJournal`: it blocks in git.
@concurrent
public func loadUndoPreview(
    at path: String, firstStep: JournalEntryID, finalStep: JournalEntryID
) async throws -> JournalUndoPreview {
    let context = try await WorktreeContext.resolve(path: path)
    return try JournalUndoPreview.preview(firstStep: firstStep, finalStep: finalStep, in: context)
}

/// Redoes one journal step at `path` (#0393) — Edit ▸ Redo. The same shape
/// as `undoJournal` above; `redo` walks the chain back toward present.
///
/// - Throws: `JournalUndo.Error.nothingToRedo` when the chain has no redo
///   step left, or `GitProcess.Failure` for anything else.
@concurrent
@discardableResult
public func redoJournal(at path: String) async throws -> [JournalRestore.Report] {
    let context = try await WorktreeContext.resolve(path: path)
    return try JournalUndo.redo(in: context)
}

/// #0553 (guide §11 decision 44): everything a repository window reads on
/// open and after every in-app mutation, loaded together.
///
/// `nonisolated`: a plain immutable value type, built by the `@concurrent`
/// loader below -- the same reasoning as `RepositorySummary`.
public nonisolated struct RepositoryWindowLoad: Sendable {
    public let summary: RepositorySummary
    /// Empty when the log cannot be read (an unborn branch).
    public let history: [CommitLogEntry]
    public let graphRows: [GraphRow]
    /// `nil` when the sidebar read failed.
    public let sidebar: RepositorySidebarSummary?
    /// `nil` when the listing failed or the repository never checkpointed.
    public let journalListing: JournalList.Listing?
    /// Empty when the read failed.
    public let remoteNames: [String]
    /// #0552: `history` indexed against `sidebar?.refs`.
    public let historyIndex: HistoryIndex
}

/// Loads a repository window's six reads at once (#0553). They were awaited
/// one after another; on git/git that took 0.62-0.68 s and running them
/// together takes 0.20-0.21 s (measured 2026-09-30, release build, three
/// runs each). Only the summary's failure throws -- the other five fall
/// back exactly as `ContentView.reload()` always let them: a repository
/// whose log cannot be read must still show its header and status.
///
/// `@concurrent`, like every loader in this file; each `async let` child
/// runs its own `@concurrent` loader, so the `git` processes overlap. The
/// index is built here too, off the main actor.
@concurrent
public func loadRepositoryWindow(at path: String) async throws -> RepositoryWindowLoad {
    async let summary = loadRepositorySummary(at: path)
    async let history = loadCommitHistory(at: path)
    async let graphRows = loadCommitGraph(at: path)
    async let sidebar = loadRepositorySidebar(at: path)
    async let journalListing = loadJournalListing(at: path)
    async let remoteNames = loadRemoteNames(at: path)
    let loadedSummary = try await summary
    let loadedHistory = (try? await history) ?? []
    let loadedSidebar = try? await sidebar
    return RepositoryWindowLoad(
        summary: loadedSummary,
        history: loadedHistory,
        graphRows: (try? await graphRows) ?? [],
        sidebar: loadedSidebar,
        journalListing: try? await journalListing,
        remoteNames: (try? await remoteNames) ?? [],
        historyIndex: HistoryIndex(entries: loadedHistory, refs: loadedSidebar?.refs))
}
