// ContentView.swift — moved from Switchyard/ by #0126.
//
// #0339: shows a real repository, picked by the user. No hardcoded path and
// no attempt to guess a repository at launch — a chosen folder that is not a
// repository shows the error, not an empty list (#0140, guide §9 M1
// criterion 3).
//
// #0080: splits the **loaded** state only into three panes -- Sidebar /
// History / Detail. The empty, loading and error states below stay exactly
// as #0339 left them: full-window, no panes.
//
// `HSplitView`, not `NavigationSplitView`: three fixed peer panes with plain
// drag-to-resize dividers is exactly what `HSplitView` gives for free, while
// `NavigationSplitView` bakes in a sidebar/detail *navigation* relationship
// (programmatic collapse, `columnVisibility`) this issue does not need and
// that would fight the "just three columns" shape #0080's planning settled
// on.
//
// #0082: the Detail pane now shows the commit selected in the History pane
// -- `CommitDetailView`, fed by `loadCommitDiff` (`RepositoryLoader.swift`).
// With nothing selected it keeps showing the #0339 status list unchanged;
// the commit view is an addition, not a replacement.

import AppKit
import SwiftUI
import YardGit

public struct ContentView: View {

    /// #0406: opens the `CommitChangesTarget` scene window.
    @Environment(\.openWindow) private var openWindow

    /// #0416: whether this view's window is the active one -- reported to
    /// `WindowStore.activeWindowID` so an open can land in the current
    /// window when it is empty.
    @Environment(\.appearsActive) private var appearsActive

    /// #0416: this window's share of the window model. The repository it
    /// shows is the tab its `tabIDs` holds -- one per window -- so every
    /// entry point that opens a repository (`RepositoryTabs.openInWindow`)
    /// is visible here. `nil` for tests and previews.
    private let window: WindowState?

    /// The tab store `window.tabIDs` points into.
    private let tabs: RepositoryTabs

    /// The repository this window shows, or `nil` when it shows none.
    /// `.task(id:)` reloads whenever this changes.
    private var repositoryPath: String? {
        Self.repositoryPath(window: window, tabs: tabs)
    }

    /// #0731: the tab this window shows -- its context names the paths the
    /// window watches, and its `externalChangeCount` is the CLI nudge.
    private var currentTab: RepositoryTab? {
        guard let tabID = window?.tabIDs.first else { return nil }
        return tabs.tab(for: tabID)
    }

    /// #0731: the running watch's coalescer, so the CLI nudge below can
    /// signal it. `nil` while no repository is shown.
    @State private var externalChanges: RefreshCoalescer?

    /// The most recent successful load. `nil` while loading or after an
    /// error, so the three states below are mutually exclusive.
    @State private var summary: RepositorySummary?

    /// Set when `loadRepositorySummary` throws — shown instead of an empty
    /// list (#0140).
    @State private var errorMessage: String?

    /// #0340's commit history for the History pane, loaded alongside the
    /// summary. Empty until the first successful load; a repository with no
    /// commits legitimately stays empty.
    @State private var history: [CommitLogEntry] = []

    /// #0052's lane-assigned commit graph, loaded alongside `history` from a
    /// separate engine call and joined to it by `oid` in
    /// `CommitHistoryView`. Empty until the first successful load, same as
    /// `history` above.
    @State private var graphRows: [GraphRow] = []

    /// #0554: `history` indexed against `sidebar?.refs` -- the chips, the
    /// commits by oid and the filter's search text `CommitHistoryView` used
    /// to rebuild on every body (guide §11 decision 44). Assigned only
    /// together with `history` and `sidebar`, from `loadRepositoryWindow`.
    @State private var historyIndex = HistoryIndex.empty

    /// The History pane's selection, keyed on `oid`. #0082's Detail pane
    /// observes it to show the selected commit.
    @State private var selectedCommit: String?
    /// #0608: the selected commit's Quick View covers History and Detail.
    /// Closed whenever the commit selection is cleared.
    @State private var isQuickViewOpen = false
    /// #0618 (guide §11 decision 50): what the content area right of the
    /// sidebar shows -- the map, or the Commit view. Per window, not
    /// persisted.
    @State private var contentMode: ContentMode = .map

    /// #0401: the sidebar ref last clicked (full ref name), highlighted
    /// there until a commit is picked in the History list.
    @State private var selectedRef: String?
    /// #0401: asks the History list to scroll a commit into view.
    @State private var historyScrollRequest: HistoryScrollRequest?

    /// #0402: the one filter field's text -- the sidebar narrows refs, the
    /// History pane dims non-matches.
    @State private var filterText = ""

    /// #0065: the Sidebar pane's selected recorded resolution, keyed on
    /// conflict id. Selecting one clears the commit selection and the other
    /// way round — the Detail pane shows whichever was picked last — which
    /// the two selection bindings below do in their `set` closures.
    @State private var selectedResolution: String?

    /// The selected resolution's entry, resolved from `sidebar` at
    /// selection time and held as a value: after a forget the sidebar
    /// reloads, the entry leaves the recorded set, and this pane keeps
    /// showing what was selected until a new selection replaces it.
    @State private var selectedResolutionEntry: Rerere.Entry?

    /// `loadRerereResolution`'s result for `selectedResolution`, loaded by
    /// the `.task(id: selectedResolution)` below. `nil` while loading.
    @State private var selectedResolutionDiff: Rerere.Resolution?

    /// Set when `loadRerereResolution` throws.
    @State private var selectedResolutionDiffError: String?

    /// `loadCommitDiff`'s result for `selectedCommit`, loaded by the
    /// `.task(id: selectedCommit)` below. `nil` while loading or when
    /// nothing is selected; `[]` for a genuinely empty diff once loaded.
    @State private var selectedCommitDiff: [FileDiff]?

    /// Set when `loadCommitDiff` throws — shown in the Detail pane instead
    /// of a blank diff.
    @State private var selectedCommitDiffError: String?

    /// #0375: the commit the Split sheet is open for — `nil` when it is
    /// not. The subject and message are resolved from `history` at menu
    /// time and carried by the request, so a refresh while the sheet is
    /// open cannot change them.
    @State private var splitRequest: SplitCommitRequest?

    /// #0359: the action running right now, `nil` when none. Feeds the
    /// menu's `isBusy` — every item disables with "Another operation is
    /// still running" — and the header's progress line. `defer` clears it
    /// on every exit; there is no Cancel button, because the engine calls
    /// are synchronous and cannot be cancelled, and signing may raise a
    /// prompt the user must be able to reach.
    @State private var runningAction: CommitAction?

    /// #0394: one of the header's conflict actions (Resolve Conflicts…,
    /// Continue, Abort) is running. Folded into `isBusy` so the row menu's
    /// items disable with it — a second engine write is dropped rather than
    /// queued, the same guard `runningAction` gives the commit actions.
    @State private var conflictActionRunning = false

    /// #0359: set when a commit action's engine call throws — shown as the
    /// failure alert. #0375's split failure alert folded into this.
    @State private var actionFailure: CommitActionFailure?

    /// #0359: the pending prompt from the commit action menu — the sheet
    /// for Edit Message, Squash with Parent, Add Tag, Create Branch and
    /// Edit Local Branch. Delete Commit… presents through `pendingDelete`
    /// below; Split… presents through `splitRequest` above (#0375).
    @State private var actionPrompt: CommitActionPrompt?

    /// #0359: the acted-on commit's chain index, captured when a prompt
    /// opens so the post-run selection lands on it at its new position.
    @State private var actionPromptIndex: Int?

    /// #0359: the pending Delete Commit… confirmation.
    @State private var pendingDelete: PendingDelete?

    /// #0081's Sidebar pane content: refs and worktrees, loaded alongside
    /// the summary. `nil` while loading -- `sidebarPane` shows a spinner
    /// rather than an empty list in that window.
    @State private var sidebar: RepositorySidebarSummary?

    /// #0443: the Changes view's mutation running right now, `nil` when
    /// none. Folded into `isBusy` and the Edit menu's busy check, the same
    /// guard `runningAction` gives the commit actions.
    @State private var runningWorkingChange: WorkingChange?

    /// #0496: the stash selected in the sidebar, by oid (guide §11
    /// decision 36). Selecting one clears every other selection, and the
    /// Detail pane shows it; a pop or drop that removes it lets the pane
    /// fall back to the Changes view.
    @State private var selectedStash: String?
    /// #0496: `loadStashDiff`'s result for `selectedStash`; `nil` while
    /// loading.
    @State private var selectedStashDiff: [FileDiff]?
    @State private var selectedStashDiffError: String?
    /// #0517: the file inspector the Detail pane shows over the selection
    /// (guide §11 decision 39); `nil` when none is open. Any selection the
    /// user makes closes it; a commit clicked inside it does not.
    @State private var fileInspector: FileInspectorTarget?
    /// #0496: the stash action running right now, folded into `isBusy`
    /// and the Edit menu's busy check like `runningWorkingChange`.
    @State private var runningStash: StashAction?
    /// #0496: the Drop… confirmation on screen; `nil` when none is.
    @State private var pendingStashDrop: StashDropConfirmation?
    /// #0510: the ref action running right now (guide §11 decision 38),
    /// folded into `isBusy` and the Edit menu's busy check.
    @State private var runningRef: RefAction?
    /// #0510: the Delete Branch… / Delete Tag… confirmation on screen, or
    /// the second one an unmerged branch asks.
    @State private var pendingRefDelete: RefDeleteConfirmation?
    /// #0510: the checkout the engine refused because it would overwrite
    /// local changes; the alert offers Stash Changes and Switch.
    @State private var checkoutBlocked: CheckoutBlocked?
    /// #0532: the remote action running right now (guide §11 decision
    /// 41), folded into `isBusy` and the Edit menu's busy check.
    @State private var runningRemoteAction: RemoteAction?
    /// #0532: the Add Remote… / Edit URL… / Rename Remote… sheet on screen.
    @State private var remoteSheet: RemoteSheetRequest?
    /// #0532: the Remove Remote… confirmation on screen.
    @State private var pendingRemoteRemoval: RemoteRemovalConfirmation?

    /// #0457: the toolbar's network operation running right now, `nil` when
    /// none. Folded into `isBusy` and the Edit menu's busy check, the same
    /// guard `runningWorkingChange` gives the Changes view.
    @State private var runningRemote: RemoteOperation?

    /// #0794: the window's content width, which decides whether Fetch,
    /// Pull and Push have room for their titles
    /// (`ToolbarLayout.remoteLabel`). Written by `onGeometryChange` only.
    @State private var toolbarWindowWidth: CGFloat = 1024

    /// #0457: the repository's configured remote names. Empty disables all
    /// three toolbar buttons. Loaded with the summary and on every refresh.
    @State private var remoteNames: [String] = []

    /// #0458: the running network operation's engine call, so the progress
    /// line's Cancel can cancel it. Cancelling terminates the `git` child;
    /// it never cancels the refresh that follows.
    @State private var remoteTask: Task<Void, any Error>?

    /// #0444: bumped after every in-place refresh, so the Changes view
    /// reloads its diffs even when the status kept its shape.
    @State private var workingTreeRevision = 0

    /// #0445: the Changes view's draft commit message; #0466: with its
    /// Amend checkbox. Held here, not in the view, so it survives selecting
    /// a commit and coming back.
    @State private var commitDraft = CommitDraft()

    /// #0564: where `commitDraft` is kept between windows (guide §11
    /// decision 45).
    private let draftStore = CommitDraftStore()

    /// #0565: the repository's `commit.template`, comments stripped; `nil`
    /// when it has none. Read when the window opens a repository.
    @State private var commitTemplate: String?

    /// #0393: the journal listing for the open repository — the chain state
    /// the Edit menu's Undo and Redo titles and enabled flags read. `nil`
    /// while loading or with no repository open, which leaves both items
    /// disabled with their plain titles.
    @State private var journalListing: JournalList.Listing?

    /// #0393: true while a journal traversal (undo or redo) runs. Both menu
    /// items disable with it, the same guard `runningAction` gives the
    /// commit actions.
    @State private var journalRunning = false

    /// #0393: set when a journal traversal throws — presented as the
    /// failure alert. #0625: in plain words, with Show in Map or Show
    /// Changes when the refusal names a moved ref or later edits.
    @State private var journalFailure: JournalRefusal?

    /// #0393: the not-clean traversal report's note — a branch a sibling
    /// worktree has checked out was left as it is — presented as an
    /// informational alert. Nil for the ordinary, clean case.
    @State private var journalNotice: String?

    /// #0614: what the window's last commit action or journal step did, for
    /// the status line — pinned to the journal state it left, so it shows
    /// only until anything else moves the chain (`StatusLine.message`).
    @State private var statusNote: StatusLineNote?

    /// #0216's transport pane model, injected by the app target from its own
    /// `AgentRegistrar`/`AppXPCServer` state. `nil` when nothing is injected
    /// (tests, previews) and the pane is not rendered at all.
    public var transportStatus: TransportStatusModel?

    /// #0055's review centre, injected by the app target. While this view
    /// shows a repository, the pending review for THAT repository presents
    /// as this view's sheet — per-tab, never app-modal: a review on one
    /// repository does not block another's window. `nil` when nothing is
    /// injected (tests, previews) and no sheet is ever presented.
    public var reviews: ReviewCenter?

    /// #0056's ask centre, injected by the app target. The HEAD of a
    /// repository's pending-ask queue presents as this view's sheet — the
    /// first still-pending model for this repository, since registration
    /// order is queue order. Per-tab like reviews; asks on one repository
    /// never block another's window.
    public var asks: AskCenter?

    /// #0057's resolve centre, injected by the app target. The pending
    /// resolve for THIS repository presents as this view's sheet — one pane
    /// per repository, the review semantics. Per-tab like reviews; a resolve
    /// on one repository never blocks another's window. `nil` when nothing
    /// is injected (tests, previews) and no pane is ever presented.
    public var resolves: ResolveCenter?

    /// #0394: registers the app-side pending resolve behind the header's
    /// Resolve Conflicts… button, injected by the app target. The await
    /// returns when the human decides (the pane's resolution path), the
    /// request times out, or the request is superseded; the pane itself
    /// opens through the `resolves.activePane` sheet binding above when
    /// `pendingDidRegister` fires. `nil` when nothing is injected (tests,
    /// previews) — `beginResolve` below then only refreshes.
    public var onBeginInAppResolve: ((String) async -> Void)?

    /// The transport pane's disclosure state. Local UI state, so `@State`
    /// is the right home; nothing else reads it.
    @State private var transportExpanded = false

    /// #0633: the branch control leads — "main ▾  in sync with
    /// origin"; its menu switches branch through `runRefAction`, so
    /// Undo reverts it like a sidebar switch.
    private var branchToolbarControl: some View {
        ToolbarBranchControl(
            state: summary?.whereAmI,
            remotes: remoteNames,
            context: sidebar.map {
                RefActionContext.make(
                    summary: $0, whereAmI: summary?.whereAmI,
                    isBusy: isBusy || journalRunning)
            },
            onSwitch: { runRefAction(.switchBranch(name: $0)) })
    }

    /// #0457: Fetch, Pull and Push (guide §11 decision 32). Each is
    /// disabled with its reason as help text, and all three while
    /// anything else runs.
    private var remoteToolbarButtons: some View {
        ForEach(RemoteOperation.allCases, id: \.self) { operation in
            let reason = remoteDisabledReason(operation)
            // #0633: "Pull ↓3", "Push ↑2" — the count it would move.
            // #0794 round 2: the title carries the count, so the visible
            // title is the accessibility label and leads the help.
            let title = ToolbarBranchStatus.buttonTitle(operation, for: summary?.whereAmI)
            Button {
                runRemote(operation)
            } label: {
                Label(title, systemImage: operation.systemImage)
            }
            .help(reason ?? operation.help(title: title))
            .disabled(reason != nil || isBusy || journalRunning)
            .accessibilityIdentifier("toolbar-\(operation.rawValue)")
        }
        // #0794: titled while the toolbar fits the window, icons alone
        // below that (#0653's budget, `ToolbarLayout`).
        .toolbarLabelMode(ToolbarLayout.remoteLabel(
            windowWidth: toolbarWindowWidth, state: summary?.whereAmI, remotes: remoteNames,
            undoTitle: journalMenuTarget?.undoTitle ?? "Undo",
            redoTitle: journalMenuTarget?.redoTitle ?? "Redo"))
    }

    /// A `public struct`'s memberwise initialiser is **internal**. Without this,
    /// `ContentView()` is unreachable from the app target — the same defect
    /// #0116 found on `WorktreeStatusEntry`, and one `@testable import` hides it
    /// because `@testable` grants internal access.
    ///
    /// #0435: there is no per-view repository seam. A window shows only what
    /// its `window` model holds, so a launch-argument repository is opened
    /// into the launch window's model (`RepositoryOpener.open(path:)`) like
    /// any other open. The old `initialRepositoryPath` fallback made every
    /// window of a `-uiTestRealSurfaces` launch show the launch repository.
    public init(
        transportStatus: TransportStatusModel? = nil,
        reviews: ReviewCenter? = nil,
        asks: AskCenter? = nil,
        resolves: ResolveCenter? = nil,
        onBeginInAppResolve: ((String) async -> Void)? = nil,
        window: WindowState? = nil,
        tabs: RepositoryTabs = .shared
    ) {
        self.transportStatus = transportStatus
        self.reviews = reviews
        self.asks = asks
        self.resolves = resolves
        self.onBeginInAppResolve = onBeginInAppResolve
        self.window = window
        self.tabs = tabs
    }

    /// #0416: the folder a window shows -- the working tree of the tab its
    /// model holds (the repository directory for a bare repository), else
    /// nil. Pure and public so the rule is tested at the access level the
    /// app target sees.
    public static func repositoryPath(
        window: WindowState?,
        tabs: RepositoryTabs
    ) -> String? {
        guard let tabID = window?.tabIDs.first, let tab = tabs.tab(for: tabID) else {
            return nil
        }
        return tab.context.topLevel ?? tab.context.commonDir
    }

    /// #0370: the window title — the open repository's folder name, so two
    /// open windows are told apart in the Window menu, Mission Control and
    /// ⌘\` cycling — or "Switchyard" when nothing is open. A pure static so
    /// the string SwiftUI will install as the title can be unit-tested
    /// without instantiating scene machinery.
    public static func windowTitle(repositoryPath: String?) -> String {
        repositoryPath.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "Switchyard"
    }

    /// #0370: the window subtitle — the current branch, "detached HEAD"
    /// when HEAD points at no branch, empty while nothing is loaded. Pure
    /// for the same reason as `windowTitle(repositoryPath:)`.
    public static func windowSubtitle(summary: RepositorySummary?) -> String {
        summary.map { $0.whereAmI.branch ?? "detached HEAD" } ?? ""
    }

    public var body: some View {
        Group {
            if let repositoryPath {
                if let summary {
                    repositoryView(summary: summary)
                } else if let errorMessage {
                    statusMessageView(
                        systemImage: "exclamationmark.triangle",
                        title: "Couldn't open \(repositoryPath)",
                        detail: errorMessage
                    )
                } else {
                    ProgressView("Loading \(repositoryPath)…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                statusMessageView(
                    systemImage: "folder.badge.questionmark",
                    title: "No repository open",
                    detail: nil
                )
            }
        }
        // #0370: the window title names the open repository — the folder
        // name, so two open windows are told apart in Mission Control, the
        // Window menu and ⌘` cycling — with the current branch as the
        // subtitle, "detached HEAD" when HEAD points at no branch. With
        // nothing open the title falls back to "Switchyard". The strings are
        // derived by the public pure helpers below so they can be tested at
        // the access level the app target sees.
        .navigationTitle(Self.windowTitle(repositoryPath: repositoryPath))
        .navigationSubtitle(Self.windowSubtitle(summary: summary))
        .frame(minWidth: PaneLayout.windowMinWidth, minHeight: 480)
        // #0417: repository windows are native tabs of one another.
        .background(RepositoryWindowTabbingAccessor(windowID: window?.id))
        // #0216: the transport pane, pinned below whatever the window shows —
        // it is app-global, not per-repository, and the "the CLI can't
        // connect" diagnosis usually happens with no repository open. Only
        // rendered when the app target injected a model; tests and previews
        // pass nothing and see nothing. #0789: below the content, not a
        // safe-area inset over it -- the HSplitView panes scrolled under it.
        .barBelow {
            if let transportStatus {
                DisclosureGroup("Transport", isExpanded: $transportExpanded) {
                    TransportStatusPane(model: transportStatus)
                        .padding()
                }
                .padding(.horizontal)
                .padding(.vertical, 6)
                .background(.bar)
            }
        }
        // #0794: the window's width picks Fetch, Pull and Push's labels.
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { toolbarWindowWidth = $0 }
        // #0794: branch, its status, the network group, the journal group
        // (`ToolbarLayout.groups`). macOS 26's toolbar merges adjacent
        // button items into one capsule whatever `ToolbarItemGroup`
        // declared them (#0740), so a fixed spacer separates the glass
        // groups, and the journal's three controls share one
        // `ToolbarItem`. The status has no glass: it is not a control.
        .toolbar {
            ToolbarItem {
                branchToolbarControl
            }
            if let state = summary?.whereAmI,
               let shown = ToolbarLayout.statusText(for: state, remotes: remoteNames) {
                ToolbarItem {
                    ToolbarBranchStatusText(
                        shown: shown,
                        sentence: ToolbarBranchStatus.syncText(for: state, remotes: remoteNames) ?? shown)
                }
                .sharedBackgroundVisibility(.hidden)
            }
            ToolbarSpacer(.fixed)
            ToolbarItemGroup {
                remoteToolbarButtons
            }
            ToolbarSpacer(.fixed)
            // #0613: Undo and Redo are named after the step (guide §11
            // decision 50). #0794 round 2: they keep the step name as
            // a visible title; icon-only AX labels are unreliable.
            ToolbarItem {
                HStack(spacing: 0) {
                    JournalToolbarButtons(target: journalMenuTarget)
                        .toolbarLabelMode(ToolbarLayout.journalLabel)
                }
            }
        }
        // #0084: dropping a folder on the window is one of the four
        // repository-open entry points, so it goes through the same
        // focus-or-open rule as File ▸ Open, the URL scheme, and XPC. The
        // Dock-icon half of drag-and-drop arrives at the app delegate's
        // `application(_:open:)` instead.
        .dropDestination(for: URL.self) { urls, _ in
            RepositoryOpener.openDropped(urls: urls) != nil
        } isTargeted: { _ in }
        .task(id: repositoryPath) {
            // #0564: the draft this repository was left with.
            commitDraft = CommitDraft(message: repositoryPath.flatMap { draftStore.load(for: $0) } ?? "")
            // #0565: an empty draft starts from commit.template.
            if let repositoryPath {
                commitTemplate = try? await loadCommitTemplate(at: repositoryPath)
                commitDraft.adoptTemplate(commitTemplate)
            }
            await reload()
            // #0731: then watch for changes made outside the window until
            // the repository changes or the window closes (this task's
            // cancellation ends the watch).
            await watchExternalChanges()
        }
        // #0416: the entry points that are not views (app delegate, XPC,
        // menu) present windows through this action; any window's copy
        // opens a window for any id.
        .onAppear {
            // #0417: a window SwiftUI opens with no value gets a fresh id
            // once this one has been shown (`idForWindowWithoutValue`).
            if let window {
                WindowStore.shared.noteShown(window.id)
            }
            WindowPresenter.shared.show = { [openWindow] id in
                NSApplication.shared.activate()
                openWindow(value: id)
            }
            // #0730: the CLI's way in -- no activation.
            WindowPresenter.shared.showInBackground = { [openWindow] id in
                openWindow(value: id)
            }
            // #0793: the repositories open at the last quit.
            OpenRepositories.openPending()
        }
        // #0730: the window closed, so its repository is no longer on screen.
        .onDisappear {
            if let window {
                WindowStore.shared.noteHidden(window.id)
            }
        }
        .onChange(of: appearsActive, initial: true) { _, isActive in
            if isActive, let window {
                WindowStore.shared.activeWindowID = window.id
            }
            if isActive, summary == nil, errorMessage != nil, repositoryPath != nil {
                // #0573: a window whose refresh failed (the repository was
                // moved, or git failed once) tries again when it comes back.
                Task { await reload() }
            }
        }
        // #0447: files edited in another app show when the user comes
        // back. In place, selection untouched, and never over a running
        // mutation — that one refreshes when it finishes. #0696: keyed on
        // the app's activation count, not `appearsActive`, so a resign and
        // regain between two renders is still seen.
        .onChange(of: AppActivation.shared.count) {
            if summary != nil, !isBusy, !journalRunning {
                Task { await refreshAfterMutation { _, _ in nil } }
            }
        }
        .task(id: selectedCommit) {
            await reloadSelectedCommitDiff()
        }
        .task(id: selectedResolution) {
            await reloadSelectedResolution()
        }
        .task(id: selectedStash) {
            await reloadSelectedStashDiff()
        }
        // #0496: Drop… asks first (guide §11 decision 36).
        .modifier(StashDropDialog(pending: $pendingStashDrop) { runStashAction($0) })
        // #0510: Delete Branch… / Delete Tag… ask first, and a refused
        // checkout offers Stash Changes and Switch (guide §11 decision 38).
        .modifier(RefActionDialogs(
            pendingDelete: $pendingRefDelete, blocked: $checkoutBlocked) { runRefAction($0) })
        // #0532: the remote sheets and Remove Remote…'s confirmation
        // (guide §11 decision 41).
        .modifier(RemoteActionDialogs(
            sheet: $remoteSheet, pendingRemoval: $pendingRemoteRemoval,
            existingNames: sidebar?.remotes.map(\.name) ?? []) { runRemoteAction($0) })
        // #0055: the pending review for the repository this view shows,
        // presented as a sheet. The centre removes a decided model — which
        // clears the binding and dismisses — and a timed-out or superseded
        // sheet stays until the human closes its banner.
        .sheet(item: Binding<ReviewSheetModel?>(
            get: {
                guard let reviews, let repositoryPath else { return nil }
                return reviews.activeSheet(forRepositoryPath: repositoryPath)
            },
            set: { newValue in
                guard newValue == nil,
                      let reviews, let repositoryPath,
                      let current = reviews.activeSheet(forRepositoryPath: repositoryPath)
                else { return }
                reviews.dismiss(current)
            }
        )) { sheetModel in
            ReviewSheet(model: sheetModel)
        }
        // #0056: the head of the pending-ask queue for the repository this
        // view shows, presented as a sheet. The centre removes a decided
        // model — which clears the binding and dismisses — and a timed-out
        // ask's banner stays until the human closes it.
        .sheet(item: Binding<AskSheetModel?>(
            get: {
                guard let asks, let repositoryPath else { return nil }
                return asks.activeSheet(forRepositoryPath: repositoryPath)
            },
            set: { newValue in
                guard newValue == nil,
                      let asks, let repositoryPath,
                      let current = asks.activeSheet(forRepositoryPath: repositoryPath)
                else { return }
                asks.dismiss(current)
            }
        )) { sheetModel in
            AskSheet(model: sheetModel)
        }
        // #0057: the pending resolve for the repository this view shows,
        // presented as a sheet. The centre removes a decided model — which
        // clears the binding and dismisses — and a timed-out or superseded
        // pane's banner stays until the human closes it.
        .sheet(item: Binding<ResolvePaneModel?>(
            get: {
                guard let resolves, let repositoryPath else { return nil }
                return resolves.activePane(forRepositoryPath: repositoryPath)
            },
            set: { newValue in
                guard newValue == nil,
                      let resolves, let repositoryPath,
                      let current = resolves.activePane(forRepositoryPath: repositoryPath)
                else { return }
                resolves.dismiss(current)
            }
        )) { paneModel in
            ResolvePane(model: paneModel)
        }
        .modifier(CommitActionOverlays(
            splitRequest: $splitRequest,
            actionPrompt: $actionPrompt,
            actionPromptIndex: $actionPromptIndex,
            pendingDelete: $pendingDelete,
            actionFailure: $actionFailure,
            commitMenuTarget: commitMenuTarget,
            repositoryPath: repositoryPath,
            branchName: summary?.whereAmI.branch,
            existingBranches: (sidebar?.refs.refs ?? []).compactMap { entry in
                entry.name.hasPrefix("refs/heads/")
                    ? String(entry.name.dropFirst("refs/heads/".count)) : nil
            },
            existingTags: (sidebar?.refs.refs ?? []).compactMap { entry in
                entry.name.hasPrefix("refs/tags/")
                    ? String(entry.name.dropFirst("refs/tags/".count)) : nil
            },
            onPromptRequest: { request in
                actionPrompt = nil
                let index = actionPromptIndex ?? 0
                actionPromptIndex = nil
                run(request, CommitAction.action(of: request), fromIndex: index)
            },
            onPromptCancel: {
                actionPrompt = nil
                actionPromptIndex = nil
            },
            onDeleteConfirmed: { delete in
                pendingDelete = nil
                let index = chainIndex(of: delete.commit) ?? 0
                run(.delete(commit: delete.commit), .delete, fromIndex: index)
            },
            onSplit: { arguments in
                splitRequest = nil
                Task { await runSplit(arguments) }
            }))
        // #0393: the menu bar's Edit menu acts on the focused window's
        // journal — titles, enabled flags and the traversal to run — the
        // same focused-scene pattern the Commit menu's target uses.
        .focusedSceneValue(\.journalMenuTarget, journalMenuTarget)
        // #0519: File ▸ Show File History… and Blame File… open the file
        // inspector in the focused window (guide §11 decision 39).
        .focusedSceneValue(\.fileInspectorMenuTarget, repositoryPath.map { path in
            FileInspectorMenuTarget(worktreePath: path, open: { inspect($0) })
        })
        // #0618: View ▸ Map (⌘1) and View ▸ Commit (⌘2), once a repository
        // is loaded.
        .focusedSceneValue(\.contentModeMenuTarget, summary.map { _ in
            ContentModeMenuTarget(mode: contentMode, select: { selectContentMode($0) })
        })
        // #0393: a not-clean traversal report. Informational — the undo or
        // redo itself succeeded; a branch a sibling worktree has checked
        // out was left as it is (guide §11 decisions 16 and 23).
        .alert(
            journalNotice ?? "",
            isPresented: Binding(
                get: { journalNotice != nil },
                set: { if !$0 { journalNotice = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        }
        // #0393: a failed traversal — a lock timeout, a cross-tool refusal —
        // names the engine's message. #0625: a moved ref or later edits in
        // plain words, with the button that goes to them.
        .alert(
            journalFailure?.title ?? "",
            isPresented: Binding(
                get: { journalFailure != nil },
                set: { if !$0 { journalFailure = nil } }
            ),
            presenting: journalFailure
        ) { refusal in
            // #0650: an undo refused for later changes can stash them and
            // undo, in one step.
            if let steps = refusal.stashAndUndoSteps {
                Button(JournalRefusal.stashAndUndoTitle) {
                    runJournal(.undo, steps: steps, stashingLaterChanges: true)
                }
            }
            if let action = refusal.action {
                Button(action.title) { followRefusal(action) }
            }
            Button("OK", role: .cancel) {}
        } message: { refusal in
            Text(refusal.message)
        }
    }

    private func repositoryView(summary: RepositorySummary) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // #0610: the header strip is gone; branch, upstream and the
            // conflict hand-off live in the status line under the map.
            // #0359: the running action's progress line. No modal. Only a
            // network operation has a Cancel button (#0458) — signing can
            // take seconds and may raise a pinentry or agent prompt the
            // user must be able to reach.
            if let progress = runningAction?.progressLabel ?? runningWorkingChange?.progressLabel
                ?? runningRemote?.progressLabel ?? runningStash?.progressLabel
                ?? runningRef?.progressLabel ?? runningRemoteAction?.progressLabel {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.small)
                    Text(progress)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    // #0458: only a network operation can be cancelled.
                    // The other engine calls are synchronous, and signing
                    // may raise a prompt the user must be able to reach.
                    if let remoteTask {
                        Button("Cancel") { remoteTask.cancel() }
                            .controlSize(.small)
                            .accessibilityIdentifier("remote-cancel")
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 4)
                Divider()
            }
            HSplitView {
                sidebarPane(summary: summary)
                    .sidePane(minWidth: PaneLayout.sidebarMinWidth, maxWidth: PaneLayout.sidebarMaxWidth)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("pane-sidebar")
                contentArea(summary: summary)
                    .mainPane(minWidth: PaneLayout.historyMinWidth + PaneLayout.detailMinWidth)
            }
        }
        // #0608: a cleared selection (the Uncommitted Changes row, a stash,
        // a resolution) leaves Quick View, so the next commit picked shows
        // the map rather than reopening it.
        .onChange(of: selectedCommit) { _, oid in
            if oid == nil { isQuickViewOpen = false }
        }
        // #0731: the app just served a CLI command for this repository.
        // Here rather than on `body`, whose modifier chain is at the
        // type-checker's limit; only a loaded window has anything to
        // refresh in place.
        .onChange(of: currentTab?.externalChangeCount) {
            externalChanges?.signal()
        }
    }

    /// #0608 (guide §11 decision 50): everything right of the sidebar. Quick
    /// View covers History and Detail; they stay in the hierarchy, hidden,
    /// so the map keeps its scroll position, open folds and keyboard focus,
    /// and ↑/↓ on it keep stepping the selection Quick View shows.
    ///
    /// #0618: the Commit view (⌘2) covers them the same way, so ⌘1 comes
    /// back to the map with its selection and scroll position intact. While
    /// Commit shows, the map is also disabled, so a key meant for the Commit
    /// view (Space, the arrows) cannot reach the hidden map.
    ///
    /// #0630: Blame and File History cover them too, full width, and take
    /// precedence over Quick View (`MapCover`). The map is disabled under
    /// the inspector, so Esc reaches the inspector's Map button
    /// (`.cancelAction`) rather than the hidden map's bubble handler.
    private func contentArea(summary: RepositorySummary) -> some View {
        let shown = QuickViewRules.shown(
            isOpen: isQuickViewOpen, selection: selectedCommit, history: history,
            repositoryPath: repositoryPath)
        let showsMap = contentMode == .map
        let cover = MapCover.resolve(
            inspectorOpen: fileInspector != nil && repositoryPath != nil, quickViewShown: shown != nil)
        let mapVisible = showsMap && cover == .none
        return ZStack {
            HSplitView {
                historyPane(summary: summary)
                    .mainPane(minWidth: PaneLayout.historyMinWidth)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("pane-history")
                detailPane(summary: summary)
                    .sidePane(minWidth: PaneLayout.detailMinWidth, maxWidth: PaneLayout.detailMaxWidth)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("pane-detail")
            }
            .opacity(mapVisible ? 1 : 0)
            .allowsHitTesting(mapVisible)
            .accessibilityHidden(!mapVisible)
            .disabled(!showsMap || cover == .fileInspector)
            .overlay {
                if showsMap {
                    switch cover {
                    case .fileInspector:
                        fileInspectorView()
                    case .quickView:
                        if let shown {
                            CommitQuickView(
                                target: shown.target, entry: shown.entry, onClose: { isQuickViewOpen = false })
                        }
                    case .none:
                        EmptyView()
                    }
                }
            }
            if !showsMap, let repositoryPath {
                workingChanges(summary: summary, repositoryPath: repositoryPath)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.background)
            }
        }
    }

    /// #0618: the sidebar's Map and Commit rows and View ▸ Map / Commit.
    /// Either switch leaves Quick View, so ⌘1 always shows the map itself.
    private func selectContentMode(_ mode: ContentMode) {
        isQuickViewOpen = false
        contentMode = mode
    }

    /// #0618: the file inspector shows in the Detail pane, which only the
    /// map mode shows -- so opening it from the Commit view or the File menu
    /// returns to the map.
    ///
    /// #0630: it covers the content area full width, so an open Quick View
    /// is closed under it -- Esc on the inspector returns to the map itself.
    private func inspect(_ target: FileInspectorTarget) {
        fileInspector = target
        isQuickViewOpen = false
        contentMode = .map
    }

    /// #0517's file inspector. #0630: shown by `contentArea` over the map,
    /// full width, not in the Detail pane. Not `Binding($fileInspector)`:
    /// that binding force-unwraps, and the closing view reads it once more
    /// after close sets `nil` (SIGTRAP in `BindingOperations.ForceUnwrapping`,
    /// measured in the VM). The getter falls back to the value it was built
    /// with.
    @ViewBuilder
    private func fileInspectorView() -> some View {
        if let repositoryPath, let inspector = fileInspector {
            FileInspectorView(
                target: Binding(
                    get: { fileInspector ?? inspector },
                    set: { fileInspector = $0 }),
                repositoryPath: repositoryPath, revision: workingTreeRevision,
                onOpenCommit: { openFromInspector(oid: $0, subject: $1) },
                onClose: { fileInspector = nil })
        }
    }

    /// #0443's Changes view. #0618: the Detail pane shows it in Map mode
    /// with nothing selected, and the Commit view shows it full width; the
    /// two never exist at once.
    private func workingChanges(summary: RepositorySummary, repositoryPath: String) -> some View {
        WorkingChangesView(
            changes: WorkingChanges(status: summary.status),
            repositoryPath: repositoryPath,
            revision: workingTreeRevision,
            isBusy: isBusy || journalRunning,
            whereAmI: summary.whereAmI,
            draft: savedDraft,
            perform: { runWorkingChange($0) },
            onInspect: { inspect($0) },
            // #0619: side by side in the Commit view.
            layout: contentMode.changesLayout)
    }

    /// #0081's real Sidebar content: branches, remotes, tags, worktrees,
    /// the stash count, and #0065's recorded rerere resolutions.
    /// `sidebar` loads alongside `summary` but off its own `@concurrent`
    /// call, so it can still be `nil` for a moment after `summary` first
    /// resolves -- a spinner covers that window rather than showing an
    /// empty list.
    private func sidebarPane(summary: RepositorySummary) -> some View {
        Group {
            if let sidebar {
                RepositorySidebarView(
                    summary: sidebar,
                    selectedResolution: Binding(
                        get: { selectedResolution },
                        set: { newValue in
                            selectedResolution = newValue
                            // Picking a resolution last is what the Detail
                            // pane shows; a stale commit selection would
                            // only keep the pane's commit branch alive.
                            if newValue != nil {
                                selectedCommit = nil
                                selectedStash = nil
                                fileInspector = nil
                            }
                        }),
                    refFilter: $filterText,
                    selectedRef: selectedRef,
                    onSelectRef: { entry in
                        selectedRef = entry.name
                        selectedResolution = nil
                        selectedStash = nil
                        fileInspector = nil
                        selectedCommit = entry.oid
                        historyScrollRequest = HistoryScrollRequest(oid: entry.oid)
                    },
                    selectedStash: selectedStash,
                    onSelectStash: { item in
                        selectedStash = item.oid
                        selectedCommit = nil
                        selectedResolution = nil
                        selectedRef = nil
                        fileInspector = nil
                    },
                    onStashAction: { runStashAction($0) },
                    onDropStash: { pendingStashDrop = StashDropConfirmation(item: $0) },
                    isBusy: isBusy || journalRunning,
                    refContext: RefActionContext.make(
                        summary: sidebar, whereAmI: summary.whereAmI,
                        isBusy: isBusy || journalRunning),
                    onRefAction: { runRefAction($0) },
                    onDeleteRef: { pendingRefDelete = $0 },
                    onRemoteCommand: { handleRemoteCommand($0) },
                    contentMode: contentMode,
                    changedFileCount: summary.status.entries.count,
                    onSelectContentMode: { selectContentMode($0) })
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    /// #0340's commit list with #0052's lane gutter beside it. The
    /// selection binding mirrors `selectedResolution`'s: picking a commit
    /// clears the rerere selection, so the Detail pane always shows
    /// whichever selection was made last. #0359: the row context menu's
    /// states and actions come from `menuStates`/`perform` below, built
    /// from this pane's own graph rows and the summary's `WhereAmI`.
    private func historyPane(summary: RepositorySummary) -> some View {
        VStack(spacing: 0) {
            // #0446: the working tree's row, above the map. Selecting it
            // clears every other selection, which is what makes the Detail
            // pane show the Changes view (guide §11 decision 30).
            WorkingChangesRow(
                fileCount: summary.status.entries.count,
                staged: summary.whereAmI.stagedCount,
                unstaged: summary.whereAmI.unstagedCount,
                untracked: summary.whereAmI.untrackedCount,
                isSelected: selectedCommit == nil && selectedResolution == nil && selectedStash == nil,
                onSelect: {
                    selectedCommit = nil
                    selectedResolution = nil
                    selectedRef = nil
                    selectedStash = nil
                    fileInspector = nil
                })
            Divider()
            commitHistory(summary: summary)
            Divider()
            statusLine(summary: summary)
        }
    }

    /// #0610: the one status line under the map — branch, upstream and the
    /// last journal operation. #0394's conflict hand-off moved here from the
    /// header strip: the view gates the buttons on `WhereAmI` fields itself;
    /// the closures re-derive the kind at click time from the summary that
    /// rendered them, so a refresh between render and click cannot act on a
    /// state that has already moved.
    private func statusLine(summary: RepositorySummary) -> some View {
        // #0614: "what happened · Undo", or "Undid … · Redo ⇧⌘Z"; the link
        // runs the same traversal Edit ▸ Undo / Redo does.
        let message = StatusLine.message(note: statusNote, listing: journalListing)
        return StatusLineView(
            whereAmI: summary.whereAmI,
            message: message,
            onMessageLink: { runJournal(message?.link == .redo ? .redo : .undo) },
            onResolveConflicts: { beginResolve() },
            onContinue: {
                guard let kind = ConflictHandoff.continuableKind(for: summary.whereAmI)
                else { return }
                runContinue(kind: kind)
            },
            onAbort: { runAbort() })
    }

    private func commitHistory(summary: RepositorySummary) -> some View {
        CommitHistoryView(
            entries: history, index: historyIndex, graphRows: graphRows,
            headOid: summary.whereAmI.rawHead.isEmpty ? nil : summary.whereAmI.rawHead,
            refs: sidebar?.refs,
            branchTips: sidebar?.branchTips,
            repositoryPath: repositoryPath,
            branchName: summary.whereAmI.branch,
            upstream: summary.whereAmI.upstream,
            menuStates: { oid in menuStates(for: oid, summary: summary) },
            perform: { action, oid in perform(action, oid, summary: summary) },
            scrollRequest: historyScrollRequest,
            onOpenChanges: { openChanges(for: $0) },
            quickView: $isQuickViewOpen,
            highlightQuery: filterText,
            selection: Binding(
                get: { selectedCommit },
                set: { newValue in
                    selectedCommit = newValue
                    fileInspector = nil
                    if newValue != nil {
                        selectedResolution = nil
                        selectedRef = nil
                        selectedStash = nil
                    }
                }))
    }

    /// #0082 shows the selected commit when `selectedCommit` names one
    /// found in `history`; #0065 adds the selected recorded resolution —
    /// checked first, because a rerere selection is held as a value and
    /// survives the sidebar reload a forget triggers. With nothing
    /// selected -- the #0339 behaviour -- it keeps showing today's
    /// working-tree status list unchanged.
    private func detailPane(summary: RepositorySummary) -> some View {
        Group {
            // #0630: the file inspector is no longer here -- `contentArea`
            // shows it full width over the map and this pane.
            // #0496: a selected stash, while the list still holds it.
            if let selectedStash,
               let item = sidebar?.stashes.first(where: { $0.oid == selectedStash }) {
                StashDetailView(
                    item: item,
                    repositoryPath: repositoryPath ?? "",
                    files: selectedStashDiff,
                    diffError: selectedStashDiffError,
                    isBusy: isBusy || journalRunning,
                    perform: { runStashAction($0) },
                    onDrop: { pendingStashDrop = StashDropConfirmation(item: item) })
            } else if let selectedResolutionEntry {
                RerereDetailView(
                    repositoryPath: repositoryPath ?? "",
                    entry: selectedResolutionEntry,
                    resolution: selectedResolutionDiff,
                    resolutionError: selectedResolutionDiffError,
                    onForgotten: {
                        Task { await reloadSidebarAfterForget() }
                    })
            } else if let selectedCommit, let entry = history.first(where: { $0.oid == selectedCommit }) {
                CommitDetailView(
                    entry: entry,
                    files: selectedCommitDiff,
                    diffError: selectedCommitDiffError,
                    onShowChanges: { openChanges(for: entry.oid) },
                    onInspect: { inspect($0) }
                )
            } else if let repositoryPath, contentMode == .map {
                // #0443: guide §11 decision 30 — with no commit selected
                // the Detail pane is the Changes view. #0618: not while the
                // Commit view shows it full width.
                workingChanges(summary: summary, repositoryPath: repositoryPath)
            }
        }
    }

    private func placeholderPane(systemImage: String, title: String, detail: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.system(size: 24))
                .foregroundStyle(.secondary)
            Text("\(title) — placeholder")
                .font(.headline)
            Text(detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background)
    }

    private func statusMessageView(systemImage: String, title: String, detail: String?) -> some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.headline)
            if let detail {
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button("Choose Folder…") {
                chooseFolder()
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// `NSOpenPanel` limited to directories, routed through
    /// `RepositoryOpener.chooseAndOpen` (#0084) so the toolbar button and
    /// the empty-state button obey the same focus-or-open rule as every
    /// other entry point: an already-open repository is focused, not
    /// duplicated, and a non-repository shows the shared refusal message.
    /// No repository validation happens here — the resolver inside
    /// `open(path:)` is the single gate.
    private func chooseFolder() {
        // #0416: the window model is the one authority -- the open lands in
        // this window when it is empty, or in a new one, and this view
        // follows its model, so nothing is assigned here.
        RepositoryOpener.chooseAndOpen(store: tabs)
    }

    /// #0406: opens `oid`'s changes window. `WindowGroup(for:)` focuses an
    /// existing window for an equal target rather than opening a second one.
    private func openChanges(for oid: String) {
        guard let repositoryPath,
              let entry = history.first(where: { $0.oid == oid }) else { return }
        openWindow(value: CommitChangesTarget(
            repositoryPath: repositoryPath, oid: oid, subject: entry.subject))
    }

    /// #0517: a commit clicked in the file inspector (guide §11 decision
    /// 39). One History has loaded is selected there and scrolled to; an
    /// older one opens its changes window. #0630: the inspector covers the
    /// map, so selecting closes it -- the map shows the commit, with its
    /// bubble and the Detail pane beside it.
    private func openFromInspector(oid: String, subject: String) {
        guard let repositoryPath else { return }
        switch FileInspectorLink.resolve(
            oid: oid, subject: subject, repositoryPath: repositoryPath,
            loaded: Set(history.map(\.oid))) {
        case let .selectInHistory(oid):
            fileInspector = nil
            selectedRef = nil
            selectedStash = nil
            selectedResolution = nil
            selectedCommit = oid
            historyScrollRequest = HistoryScrollRequest(oid: oid)
        case let .openChanges(target):
            openWindow(value: target)
        }
    }

    private func reload() async {
        guard let repositoryPath else { return }
        errorMessage = nil
        summary = nil
        history = []
        graphRows = []
        historyIndex = .empty
        sidebar = nil
        selectedCommit = nil
        selectedResolution = nil
        selectedResolutionEntry = nil
        selectedResolutionDiff = nil
        selectedResolutionDiffError = nil
        selectedStash = nil
        fileInspector = nil
        selectedCommitDiff = nil
        selectedCommitDiffError = nil
        journalListing = nil
        journalFailure = nil
        journalNotice = nil
        statusNote = nil
        do {
            // #0554: the six reads run at once (#0553). Only the summary's
            // failure is an error: a repository whose log cannot be read (an
            // unborn branch has no HEAD) still shows its header and status,
            // and a failed journal listing or remote read leaves the Edit
            // menu's plain titles or the toolbar's buttons disabled.
            let load = try await loadRepositoryWindow(at: repositoryPath)
            summary = load.summary
            history = load.history
            graphRows = load.graphRows
            historyIndex = load.historyIndex
            sidebar = load.sidebar
            journalListing = load.journalListing
            remoteNames = load.remoteNames
        } catch {
            errorMessage = String(describing: error)
        }
    }

    /// #0731: refreshes the window when the repository changes outside it
    /// -- FSEvents on the paths `git rev-parse` named, and the CLI nudge --
    /// through the same in-place `refreshAfterMutation` an in-app action
    /// and #0447's activation use. Runs until the calling task is cancelled.
    private func watchExternalChanges() async {
        guard let context = currentTab?.context else { return }
        let coalescer = RefreshCoalescer(
            settle: { try await Task.sleep(for: .milliseconds(300)) },
            refresh: { paths in await refreshForExternalChange(paths: paths, context: context) })
        externalChanges = coalescer
        let events = RepositoryEventStream(paths: RepositoryChangeFilter.watchRoots(for: context)) { paths in
            Task { @MainActor in coalescer.signal(paths: paths) }
        }
        await coalescer.run()
        withExtendedLifetime(events) {}
        if externalChanges === coalescer {
            externalChanges = nil
        }
    }

    /// #0731: one coalesced round. Never over a running in-app mutation --
    /// that one refreshes when it finishes -- and not for a batch of
    /// ignored working-tree paths.
    private func refreshForExternalChange(paths: Set<String>, context: WorktreeContext) async {
        guard !isBusy, !journalRunning else { return }
        guard await RepositoryChangeFilter.needsRefresh(paths: paths, context: context) else { return }
        guard !isBusy, !journalRunning else { return }
        if summary != nil {
            await refreshAfterMutation { _, _ in nil }
        } else if errorMessage != nil {
            // #0573's case: a window whose load failed tries again.
            await reload()
        }
    }

    /// Loads the diff for `selectedCommit`, keyed by `.task(id:)` so a new
    /// selection cancels an in-flight load for the previous one. Nothing to
    /// load with no repository open or no commit selected -- that is the
    /// #0339 status-list branch in `detailPane`, not an error.
    private func reloadSelectedCommitDiff() async {
        selectedCommitDiffError = nil
        selectedCommitDiff = nil
        guard let repositoryPath, let selectedCommit else { return }
        do {
            selectedCommitDiff = try await loadCommitDiff(at: repositoryPath, revision: selectedCommit)
        } catch {
            selectedCommitDiffError = String(describing: error)
        }
    }

    /// #0065: resolves the selected resolution's entry from the loaded
    /// sidebar and loads its recorded diff, keyed by `.task(id:)` the same
    /// way `reloadSelectedCommitDiff` is. The entry is held as a value (see
    /// `selectedResolutionEntry`) so a forget's sidebar reload — which
    /// removes the entry from the recorded set — does not blank the pane
    /// the user is looking at.
    private func reloadSelectedResolution() async {
        selectedResolutionDiffError = nil
        selectedResolutionDiff = nil
        guard let selectedResolution else {
            selectedResolutionEntry = nil
            return
        }
        selectedResolutionEntry = sidebar?.rerere.entries.first {
            $0.conflictID == selectedResolution
        }
        guard let repositoryPath else { return }
        do {
            selectedResolutionDiff = try await loadRerereResolution(
                at: repositoryPath, conflictID: selectedResolution)
        } catch {
            selectedResolutionDiffError = String(describing: error)
        }
    }

    /// #0496: loads the selected stash's files, keyed by `.task(id:)` the
    /// way `reloadSelectedCommitDiff` is.
    private func reloadSelectedStashDiff() async {
        selectedStashDiffError = nil
        selectedStashDiff = nil
        guard let repositoryPath, let selectedStash else { return }
        do {
            selectedStashDiff = try await loadStashDiff(at: repositoryPath, oid: selectedStash)
        } catch {
            selectedStashDiffError = String(describing: error)
        }
    }

    /// #0065: after a successful forget, reload the sidebar so the
    /// forgotten entry leaves the Rerere section. The full reload is not
    /// needed — a forget touches the rr-cache only — and the detail pane
    /// keeps showing the forgotten resolution from its held entry.
    private func reloadSidebarAfterForget() async {
        guard let repositoryPath else { return }
        sidebar = try? await loadRepositorySidebar(at: repositoryPath)
    }

    // MARK: - #0359: commit actions

    /// #0359: an action is running, or #0375's split is. Feeds the menu's
    /// `isBusy` — every item disables with "Another operation is still
    /// running" — so a second action is dropped rather than queued. #0394:
    /// the header's conflict actions take the same guard through
    /// `conflictActionRunning`.
    private var isBusy: Bool {
        runningAction != nil || conflictActionRunning || runningWorkingChange != nil
            || runningRemote != nil || runningStash != nil || runningRef != nil
            || runningRemoteAction != nil
    }

    /// The owners map the row gutter colours with, which the Merge into
    /// Current Branch and Edit Local Branch rules read: the branch that
    /// owns a node is the branch Merge merges; a local branch whose tip
    /// names the node is the one Edit Local Branch edits.
    private var owners: [String: BranchTip] {
        guard let refs = sidebar?.refs else { return [:] }
        return BranchOwnership.owners(in: graphRows, tips: BranchOwnership.tips(from: refs))
    }

    /// #0359: the menu states for one node — its shape from this pane's
    /// graph rows, the branch context from the summary's `WhereAmI`, the
    /// in-progress-operation guards from `TrackingSummary`.
    private func menuStates(for oid: String, summary: RepositorySummary) -> [CommitActionState] {
        guard let context = CommitActionContext.make(
            oid: oid, rows: graphRows, whereAmI: summary.whereAmI,
            owners: owners, isBusy: isBusy)
        else {
            return CommitActionRules.allDisabled(reason: "This commit is no longer in the loaded history")
        }
        return CommitActionRules.states(for: context)
    }

    /// The menu bar's Commit menu target: the selected commit's states and
    /// the same `perform` the context menu calls, so both menus act
    /// identically. `nil` — nothing selected, nothing loaded — leaves every
    /// item disabled with "Select a commit first".
    private var commitMenuTarget: CommitMenuTarget? {
        guard let summary, let selectedCommit else { return nil }
        return CommitMenuTarget(
            states: menuStates(for: selectedCommit, summary: summary),
            perform: { action in perform(action, selectedCommit, summary: summary) })
    }

    /// #0393: the menu bar's Edit menu target — the journal's chain state
    /// and the traversal to run. `nil` with no repository open, which
    /// leaves both items disabled with their plain titles. Both items also
    /// disable while a commit action or a traversal is running, so a second
    /// engine write is dropped rather than queued behind the journal's lock
    /// timeout.
    private var journalMenuTarget: JournalMenuTarget? {
        guard repositoryPath != nil else { return nil }
        let busy = runningAction != nil || journalRunning || runningWorkingChange != nil
            || runningRemote != nil || runningStash != nil || runningRef != nil
            || runningRemoteAction != nil
        let undoOperation = JournalMenu.undoOperation(in: journalListing)
        return JournalMenuTarget(
            undoTitle: JournalMenuTitles.undo(operation: undoOperation),
            redoTitle: JournalMenuTitles.redo(
                operation: JournalMenu.redoOperation(in: journalListing)),
            undoDisabledReason: JournalMenu.undoDisabledReason(
                operation: undoOperation,
                hasStep: journalListing?.state.undoTarget != nil, busy: busy),
            redoDisabledReason: JournalMenu.redoDisabledReason(
                hasStep: journalListing?.state.redoTarget != nil, busy: busy),
            undoRows: JournalUndoList.rows(in: journalListing),
            undoRowsEnabled: !busy,
            performUndoSteps: { runJournal(.undo, steps: $0) },
            performStashAndUndoSteps: { runJournal(.undo, steps: $0, stashingLaterChanges: true) },
            loadUndoPreview: { [repositoryPath] first, final in
                try await loadUndoPreview(at: repositoryPath ?? "", firstStep: first, finalStep: final)
            },
            perform: { runJournal($0) })
    }

    /// The acted-on commit's index on `HEAD`'s first-parent chain, captured
    /// at dispatch time so the post-rewrite selection lands on the acted-on
    /// commit at its new position.
    private func chainIndex(of oid: String) -> Int? {
        guard let summary, !summary.whereAmI.rawHead.isEmpty else { return nil }
        return FirstParentChain.oids(in: graphRows, from: summary.whereAmI.rawHead)
            .firstIndex(of: oid)
    }

    /// #0359: dispatches one menu action for `oid`. The input-free actions
    /// run at once; the sheet- and confirmation-composed ones open their
    /// prompts, which call back into `run` with the composed request.
    private func perform(_ action: CommitAction, _ oid: String, summary: RepositorySummary) {
        guard !isBusy else { return }
        let entry = history.first(where: { $0.oid == oid })
        let subject = entry?.subject ?? oid
        let chain = summary.whereAmI.rawHead.isEmpty
            ? [] : FirstParentChain.oids(in: graphRows, from: summary.whereAmI.rawHead)
        switch action {
        case .editMessage:
            actionPromptIndex = chain.firstIndex(of: oid) ?? 0
            actionPrompt = .editMessage(
                commit: oid, subject: subject, message: entry?.message ?? "")
        case .squashIntoParent:
            // #0374: the engine's pre-fill — the parent's message and this
            // commit's, combined. The parent is the next commit on the
            // chain; outside the loaded window it contributes nothing.
            let parentMessage = chain.count > 1
                ? history.first(where: { $0.oid == chain[1] })?.message ?? "" : ""
            actionPromptIndex = chain.firstIndex(of: oid) ?? 0
            actionPrompt = .squash(
                commit: oid, subject: subject,
                message: Squash.combinedMessage(
                    parent: parentMessage, child: entry?.message ?? ""))
        case .split:
            beginSplit(of: oid)
        case .delete:
            pendingDelete = PendingDelete(commit: oid, subject: subject)
        case .addTag:
            actionPromptIndex = chain.firstIndex(of: oid) ?? 0
            actionPrompt = .addTag(commit: oid, subject: subject)
        case .createBranch:
            actionPromptIndex = chain.firstIndex(of: oid) ?? 0
            actionPrompt = .createBranch(commit: oid, subject: subject)
        case .editLocalBranch:
            guard let branch = owners[oid], !branch.isRemote, branch.oid == oid else { return }
            actionPromptIndex = chain.firstIndex(of: oid) ?? 0
            actionPrompt = .renameBranch(old: branch.name, commit: oid, subject: subject)
        case .checkOutDetached:
            // #0511: the ref path, so a refusal can offer Stash Changes.
            runRefAction(.detach(commit: oid))
        case .fixupIntoParent, .swapWithParent, .swapWithChild, .revert, .cherryPick,
             .merge, .rebaseOnto, .setBranchTip:
            guard let request = CommitActionRequest.make(
                for: action, oid: oid, chain: chain, owners: owners)
            else { return }
            run(request, action, fromIndex: chain.firstIndex(of: oid) ?? 0)
        }
    }

    /// #0359: runs one engine-backed commit action and refreshes the panes
    /// in place. The engine call runs inside its own journal checkpoint —
    /// one undo step, as the CLI verbs are — so this adds no checkpoint of
    /// its own. On failure the alert names the typed refusal; the refresh
    /// happens after a failure too, because a conflicted replay leaves the
    /// repository mid-cherry-pick and only a refresh makes the header say
    /// so — and the refreshed `WhereAmI` then disables every item with that
    /// same sentence.
    private func run(_ request: CommitActionRequest, _ action: CommitAction, fromIndex index: Int) {
        guard let repositoryPath else { return }
        runningAction = action
        // #0614: worded now — the rewrite replaces the oids it names.
        let done = StatusLine.done(
            request, head: summary?.whereAmI.rawHead ?? "", history: history)
        Task {
            defer { runningAction = nil }
            var succeeded = true
            do {
                try await performCommitAction(request, at: repositoryPath)
            } catch {
                succeeded = false
                actionFailure = CommitActionFailure.make(for: action, error: error)
            }
            await refreshAfterMutation { rows, newHead in
                succeeded
                    ? RewriteSelection.oid(after: action, from: index, rows: rows, newHead: newHead)
                    : selectedCommit
            }
            if succeeded { noteStatus(StatusLineMessage(text: done, link: .undo)) }
        }
    }

    /// #0375: opens the Split sheet for the commit the context menu named.
    /// The subject and full message are resolved from `history` now and
    /// carried by the request; a commit no longer in `history` still opens
    /// the sheet — it falls back to the oid as its subject and lets the
    /// diff load answer whether anything is there to split.
    private func beginSplit(of oid: String) {
        guard !isBusy else { return }
        let entry = history.first(where: { $0.oid == oid })
        splitRequest = SplitCommitRequest(
            commit: oid,
            subject: entry?.subject ?? oid,
            message: entry?.message ?? "")
    }

    /// #0375: runs the split the sheet composed, after the sheet has
    /// dismissed, through the same `performCommitAction` path every other
    /// action takes. `Split.run` performs the whole rewrite inside one
    /// journal checkpoint, so `yard undo` reverses it as a single step.
    /// On failure the alert names the typed error; on success the selection
    /// moves to the second half — the remaining changes, which sit at the
    /// acted-on commit's old chain index — and the panes refresh in place.
    private func runSplit(_ arguments: SplitArguments) async {
        guard let repositoryPath else { return }
        let index = chainIndex(of: arguments.commit) ?? 0
        runningAction = .split
        defer { runningAction = nil }
        let done = StatusLine.done(
            .split(commit: arguments.commit, hunkID: arguments.hunkID, first: nil, second: nil),
            head: summary?.whereAmI.rawHead ?? "", history: history)
        do {
            try await performCommitAction(
                .split(
                    commit: arguments.commit, hunkID: arguments.hunkID,
                    first: arguments.firstMessage, second: arguments.secondMessage),
                at: repositoryPath)
            await refreshAfterMutation { rows, newHead in
                RewriteSelection.oid(
                    after: .split, from: index, rows: rows, newHead: newHead)
            }
            noteStatus(StatusLineMessage(text: done, link: .undo))
        } catch {
            actionFailure = CommitActionFailure.make(for: .split, error: error)
            await refreshAfterMutation { _, _ in selectedCommit }
        }
    }

    /// #0393: runs one journal traversal for the Edit menu and refreshes
    /// the panes through #0359's in-place refresh — never `reload()`,
    /// which blanks the window. The selection survives when its commit is
    /// still loaded and moves to `HEAD` otherwise, which a traversal that
    /// moved branches may have changed. A not-clean report presents its
    /// note; a throw presents the engine's message; the listing is re-read
    /// on every path through `refreshAfterMutation`, so the titles stay
    /// current after the chain moves.
    private func runJournal(
        _ kind: JournalMenuTarget.Kind, steps: Int = 1, stashingLaterChanges: Bool = false
    ) {
        guard let repositoryPath, runningAction == nil, runningWorkingChange == nil,
              runningRemote == nil, runningStash == nil, runningRef == nil,
              runningRemoteAction == nil, !journalRunning
        else { return }
        journalRunning = true
        // #0614: the step's name, read before the traversal moves the chain.
        let operation = kind == .undo
            ? JournalMenu.undoOperation(in: journalListing)
            : JournalMenu.redoOperation(in: journalListing)
        Task {
            defer { journalRunning = false }
            do {
                // #0650: Stash & Undo names the stash after the operation.
                let stashMessage = stashingLaterChanges
                    ? JournalRefusal.stashMessage(operation: operation) : nil
                let reports = kind == .undo
                    ? try await undoJournal(at: repositoryPath, steps: steps,
                                            stashingLaterChanges: stashMessage)
                    : try await redoJournal(at: repositoryPath)
                if let branch = reports.first(where: { $0.detachedFrom != nil })?.detachedFrom
                    ?? reports.flatMap(\.leftAlone).first {
                    journalNotice =
                        "Undone, but “\(branch)” is checked out in another worktree and was left as it is."
                }
                await refreshAfterMutation { rows, newHead in
                    // #0443: with nothing selected the Detail pane is the
                    // Changes view — Undo Stage or Undo Commit keeps it.
                    guard let selected = selectedCommit else { return nil }
                    if rows.contains(where: { $0.oid == selected }) {
                        return selected
                    }
                    return newHead.isEmpty ? nil : newHead
                }
                noteStatus(kind == .undo
                    ? StatusLine.undid(operation: operation,
                                       keptInStash: reports.contains { $0.stashed != nil })
                    : StatusLine.redid(operation: operation))
            } catch {
                // #0623: a multi-step undo from the list says so in the
                // title. #0625: a refusal says why in plain words.
                let refusal = JournalRefusal.make(
                    for: error, redo: kind == .redo, steps: steps, operation: operation)
                // The traversal refused, so the chain is where it was — but
                // the listing is cheap, and re-reading it keeps the titles
                // honest if the journal moved while the menu was open.
                journalListing = try? await loadJournalListing(at: repositoryPath)
                // #0650: the alert's Stash & Undo re-enters `runJournal`,
                // whose guard refuses while `journalRunning` is set — so it
                // is cleared before the alert is presented (#0512), not left
                // to the `defer`.
                journalRunning = false
                journalFailure = refusal
            }
        }
    }

    /// #0625: the refusal alert's button. Show in Map re-reads the
    /// repository first — another tool moved the ref, so the map is stale —
    /// then selects the ref's tip and scrolls to it, as clicking it in the
    /// sidebar does. Show Changes opens the Commit view.
    private func followRefusal(_ action: JournalRefusal.Action) {
        switch action {
        case let .showInMap(ref):
            Task {
                await refreshAfterMutation { _, _ in nil }
                let oid = ref == "HEAD"
                    ? summary?.whereAmI.rawHead
                    : sidebar?.refs.refs.first(where: { $0.name == ref })?.oid
                guard let oid, !oid.isEmpty else { return }
                selectContentMode(.map)
                selectedRef = ref == "HEAD" ? nil : ref
                selectedResolution = nil
                selectedStash = nil
                fileInspector = nil
                selectedCommit = oid
                historyScrollRequest = HistoryScrollRequest(oid: oid)
            }
        case .showChanges:
            selectContentMode(.commit)
        }
    }

    /// #0614: pins `message` to the journal state the refresh just read —
    /// the state the action left. No listing (the read failed), no note:
    /// the line falls back to what the journal names.
    private func noteStatus(_ message: StatusLineMessage) {
        statusNote = journalListing.map { StatusLineNote(message: message, state: $0.state) }
    }

    // MARK: - #0443: the Changes view

    /// #0564: `commitDraft`, saved for the repository on every edit — the
    /// one place the Changes view writes it.
    private var savedDraft: Binding<CommitDraft> {
        Binding(
            get: { commitDraft },
            set: { draft in
                commitDraft = draft
                if let repositoryPath { draftStore.save(draft.savedText, for: repositoryPath) }
            })
    }

    /// #0443: runs one Changes-view mutation — each is one journal
    /// checkpoint in the engine, so Edit ▸ Undo reverts it — then refreshes
    /// in place without touching the selection, which is `nil` while the
    /// Changes view shows. A failure presents the alert; the refresh runs
    /// anyway, because a refused commit may still have run hooks that
    /// changed files. #0445: a commit that succeeded clears the message;
    /// #0466: so does an amend, which also turns the checkbox off.
    private func runWorkingChange(_ change: WorkingChange) {
        guard let repositoryPath, !isBusy, !journalRunning else { return }
        runningWorkingChange = change
        Task {
            defer { runningWorkingChange = nil }
            var committed = false
            do {
                try await performWorkingChange(change, at: repositoryPath)
                switch change {
                case .commit, .amend:
                    commitDraft = CommitDraft(template: commitTemplate)
                    draftStore.save("", for: repositoryPath)
                    committed = true
                default: break
                }
            } catch {
                actionFailure = change.failure(for: error)
            }
            await refreshAfterMutation { _, _ in nil }
            // #0570: the message is committed; its typing steps must not
            // swallow ⌘Z, which now means Undo Commit (or Undo Amend).
            if committed, let editor = NSApp.keyWindow?.firstResponder as? NSText {
                editor.undoManager?.removeAllActions()
            }
        }
    }

    // MARK: - #0496: the stash (guide §11 decision 36)

    /// #0496: runs one stash action — one journal checkpoint in the engine,
    /// so Edit ▸ Undo reverts it — then refreshes in place. A conflict is a
    /// notice, not a failure: git applied the stash with conflict markers
    /// and the header's Resolve Conflicts… takes over. A pop or drop that
    /// removed the selected stash clears the selection, so the Detail pane
    /// shows the Changes view.
    private func runStashAction(_ action: StashAction) {
        guard let repositoryPath, !isBusy, !journalRunning else { return }
        runningStash = action
        Task {
            defer { runningStash = nil }
            do {
                let outcome = try await performStashAction(action, at: repositoryPath)
                actionFailure = action.conflictNotice(for: outcome)
            } catch {
                actionFailure = action.failure(for: error)
            }
            await refreshAfterMutation { _, _ in nil }
            if let selectedStash, sidebar?.stashes.contains(where: { $0.oid == selectedStash }) != true {
                self.selectedStash = nil
            }
        }
    }

    // MARK: - #0510: switching and deleting refs (guide §11 decision 38)

    /// #0510: runs one ref action — one journal checkpoint in the engine,
    /// so Edit ▸ Undo reverts it — then refreshes in place. Two refusals
    /// are questions, not failures: a checkout that would overwrite local
    /// changes offers Stash Changes and Switch, and an unmerged branch asks
    /// again before it is forced. Everything else is the failure alert.
    private func runRefAction(_ action: RefAction) {
        guard let repositoryPath, !isBusy, !journalRunning else { return }
        runningRef = action
        Task {
            // #0512: the follow-up question (Stash Changes and Switch, or
            // Delete Unmerged Branch) is presented only after the refresh
            // and after `runningRef` clears — shown earlier, its button runs
            // `runRefAction` while `isBusy` is still true and the click is
            // dropped by the guard above.
            var blocked: CheckoutBlocked?
            var unmerged: RefDeleteConfirmation?
            do {
                try await performRefAction(action, at: repositoryPath)
            } catch {
                if let refusal = CheckoutBlocked(action: action, error: error) {
                    blocked = refusal
                } else if case let .deleteBranch(name, false) = action,
                          case .unmergedBranch? = error as? RefManageError {
                    unmerged = .unmergedBranch(name)
                } else {
                    actionFailure = action.failure(for: error)
                }
            }
            await refreshAfterMutation { _, _ in nil }
            runningRef = nil
            if let blocked { checkoutBlocked = blocked }
            if let unmerged { pendingRefDelete = unmerged }
        }
    }

    // MARK: - #0532: remote management

    /// #0532: a Remotes-section menu item (guide §11 decision 41). Add and
    /// Rename open the sheet at once; Edit URL… reads the configured URL
    /// and Remove Remote… reads what it would delete before presenting —
    /// neither read sets a busy flag, so the question's button is never
    /// dropped by `runRemoteAction`'s guard (#0512's lesson).
    private func handleRemoteCommand(_ command: RemoteMenuCommand) {
        guard let repositoryPath, !isBusy, !journalRunning else { return }
        switch command {
        case .add:
            remoteSheet = .add
        case let .rename(remote):
            remoteSheet = .rename(remote: remote)
        case let .run(action):
            runRemoteAction(action)
        case let .editURL(remote, pushURLs):
            Task {
                do {
                    let url = try await loadConfiguredURL(remote: remote, at: repositoryPath)
                    remoteSheet = .editURL(remote: remote, url: url, pushURLs: pushURLs)
                } catch {
                    actionFailure = RemoteAction.setURL(remote: remote, url: "").failure(for: error)
                }
            }
        case let .remove(remote):
            Task {
                do {
                    let impact = try await loadRemoteRemovalImpact(remote: remote, at: repositoryPath)
                    pendingRemoteRemoval = RemoteRemovalConfirmation(remote: remote, impact: impact)
                } catch {
                    actionFailure = RemoteAction.remove(remote: remote).failure(for: error)
                }
            }
        }
    }

    /// #0532: runs one remote action and its follow-up (Add's Fetch), then
    /// refreshes in place. Fetch and Prune are the toolbar's `remoteTask`
    /// while they run, so the progress line's Cancel reaches them (#0458).
    /// A failure stops the chain; its alert is presented after the refresh
    /// and after `runningRemoteAction` clears.
    private func runRemoteAction(_ action: RemoteAction) {
        guard let repositoryPath, !isBusy, !journalRunning else { return }
        runningRemoteAction = action
        Task {
            var failure: CommitActionFailure?
            var step: RemoteAction? = action
            while let current = step {
                runningRemoteAction = current
                let work = Task { try await performRemoteAction(current, at: repositoryPath) }
                if current.usesNetwork { remoteTask = work }
                do {
                    try await work.value
                    step = current.followUp
                } catch {
                    failure = current.failure(for: error)
                    step = nil
                }
                remoteTask = nil
            }
            await refreshAfterMutation { _, _ in nil }
            runningRemoteAction = nil
            if let failure { actionFailure = failure }
        }
    }

    // MARK: - #0457: Fetch, Pull and Push

    /// #0457: why `operation`'s toolbar button is disabled, or nil when it
    /// is enabled. With no repository loaded there is nothing to act on.
    private func remoteDisabledReason(_ operation: RemoteOperation) -> String? {
        guard let summary else { return "No repository is open." }
        return operation.disabledReason(for: summary.whereAmI, remotes: remoteNames)
    }

    /// #0457: runs one network operation, then refreshes in place so the
    /// header's ahead/behind count and the history show the result. A
    /// failure presents the alert; the refresh runs anyway, because a pull
    /// that failed to fast-forward has still fetched.
    private func runRemote(_ operation: RemoteOperation) {
        guard let repositoryPath, !isBusy, !journalRunning else { return }
        runningRemote = operation
        // #0458: the engine call is its own task so Cancel reaches it and
        // nothing else: the refresh below must still run after a cancel.
        let work = Task { try await performRemoteOperation(operation, at: repositoryPath) }
        remoteTask = work
        Task {
            defer { runningRemote = nil }
            do {
                try await work.value
            } catch {
                actionFailure = operation.failure(for: error)
            }
            // Cancel goes away with the engine call; the refresh below is
            // not cancellable, so the button must not outlive the call.
            remoteTask = nil
            await refreshAfterMutation { _, _ in nil }
        }
    }

    // MARK: - #0394: the header's conflict hand-off

    /// #0394: the header's Resolve Conflicts… — registers the app-side
    /// pending resolve through the injected closure, whose await returns
    /// when the human decides in the pane (the pane itself opens through
    /// the `resolves.activePane` sheet binding when `pendingDidRegister`
    /// fires), then refreshes in place so the header shows the resolved
    /// state. With nothing injected (tests, previews) this only refreshes.
    private func beginResolve() {
        guard let repositoryPath, !isBusy else { return }
        conflictActionRunning = true
        Task {
            defer { conflictActionRunning = false }
            await onBeginInAppResolve?(repositoryPath)
            await refreshAfterMutation { _, _ in selectedCommit }
        }
    }

    /// #0394: the header's Continue — completes the in-flight operation the
    /// way git does from a terminal, through the `@concurrent` wrapper on
    /// `ConflictHandoff.runContinue`. Never called for the `Rewrite`
    /// family's detached replay (the header's gate is
    /// `ConflictHandoff.continuableKind`); the refresh uses `runJournal`'s
    /// selection rule — keep the selected commit when it is still loaded,
    /// else HEAD's new oid. A failure presents as the failure alert, and
    /// the refresh happens anyway, because only a refresh makes the header
    /// say what the repository actually shows.
    private func runContinue(kind: ConflictHandoff.Kind) {
        guard let repositoryPath, !isBusy else { return }
        conflictActionRunning = true
        Task {
            defer { conflictActionRunning = false }
            do {
                _ = try await continueInAppOperation(kind: kind, at: repositoryPath)
            } catch {
                actionFailure = CommitActionFailure(
                    title: "Couldn’t Continue \(ConflictHandoff.name(of: kind))",
                    message: String(describing: error))
            }
            await refreshAfterMutation { rows, newHead in
                if let selected = selectedCommit,
                   rows.contains(where: { $0.oid == selected }) {
                    return selected
                }
                return newHead.isEmpty ? nil : newHead
            }
        }
    }

    /// #0394: the header's Abort, already confirmed by the dialog — one
    /// journal undo restores the pre-operation entry and the operation's
    /// own `--abort` clears the conflict state files the restore leaves
    /// (`ConflictHandoff.runAbort`). A failure presents as the failure
    /// alert, and the refresh happens anyway, the same as `runContinue`.
    private func runAbort() {
        guard let repositoryPath, !isBusy else { return }
        conflictActionRunning = true
        Task {
            defer { conflictActionRunning = false }
            do {
                try await abortInAppOperation(at: repositoryPath)
            } catch {
                actionFailure = CommitActionFailure(
                    title: "Couldn’t Abort",
                    message: String(describing: error))
            }
            await refreshAfterMutation { rows, newHead in
                if let selected = selectedCommit,
                   rows.contains(where: { $0.oid == selected }) {
                    return selected
                }
                return newHead.isEmpty ? nil : newHead
            }
        }
    }

    /// #0359: re-reads after an in-app mutation without blanking the
    /// window: every value loads into a local, then all assignments happen
    /// together on one main-actor turn. `reload()` stays the
    /// open-a-repository path — it clears every selection and drops the
    /// window to the Loading spinner, the exact flicker a history rewrite
    /// must not cause.
    private func refreshAfterMutation(select: ([GraphRow], String) -> String?) async {
        guard let repositoryPath else { return }
        do {
            // #0554: one concurrent load (#0553). #0393: it re-reads the
            // journal listing too, so the Edit menu's titles and enabled
            // flags track the chain — a commit action wrote a checkpoint the
            // menu must now see.
            let load = try await loadRepositoryWindow(at: repositoryPath)
            summary = load.summary
            remoteNames = load.remoteNames
            history = load.history
            graphRows = load.graphRows
            historyIndex = load.historyIndex
            sidebar = load.sidebar
            journalListing = load.journalListing
            workingTreeRevision += 1
            if let newSelection = select(load.graphRows, load.summary.whereAmI.rawHead) {
                selectedResolution = nil
                selectedStash = nil
                selectedCommit = newSelection
            }
        } catch {
            errorMessage = String(describing: error)
            summary = nil
        }
    }
}

/// #0359: the commit action's presentations — the #0375 Split sheet, the
/// prompt sheets, the Delete Commit… confirmation, the failure alert and
/// the menu bar's focused target — as one modifier, so `body` stays inside
/// the type-checker's budget. A `ViewModifier` rather than chained
/// closures: the same shape, one level of indentation up.
private struct CommitActionOverlays: ViewModifier {
    @Binding var splitRequest: SplitCommitRequest?
    @Binding var actionPrompt: CommitActionPrompt?
    @Binding var actionPromptIndex: Int?
    @Binding var pendingDelete: PendingDelete?
    @Binding var actionFailure: CommitActionFailure?
    let commitMenuTarget: CommitMenuTarget?
    let repositoryPath: String?
    let branchName: String?
    /// #0397: short branch and tag names from the sidebar's ref snapshot —
    /// the names the prompt sheets refuse to collide with. Entries carry
    /// full refnames (`refs/heads/x`); the caller strips the namespace.
    let existingBranches: [String]
    let existingTags: [String]
    let onPromptRequest: (CommitActionRequest) -> Void
    let onPromptCancel: () -> Void
    let onDeleteConfirmed: (PendingDelete) -> Void
    let onSplit: (SplitArguments) -> Void

    func body(content: Content) -> some View {
        content
            // #0359: the menu bar's Commit menu acts on the focused
            // window's selected commit — the same states and the same
            // `perform` the row context menu uses, which is what makes the
            // shortcuts real (#0382's spike covers whether the context
            // menu's own equivalents fire while it is closed).
            .focusedSceneValue(\.commitMenuTarget, commitMenuTarget)
            // #0375: the Split sheet, for the commit the History context
            // menu's Split… item named. Choosing Split dismisses the sheet
            // first, then runs `Split.run` — one journal checkpoint,
            // undoable — through `performCommitAction`; a failure shows the
            // alert, a success refreshes the panes and selects the second
            // half.
            .sheet(item: $splitRequest) { request in
                SplitCommitSheet(
                    commit: request.commit,
                    subject: request.subject,
                    repositoryPath: repositoryPath ?? "",
                    originalMessage: request.message,
                    onSplit: onSplit,
                    onCancel: { splitRequest = nil })
            }
            // #0359: the prompt sheets the commit action menu opens.
            .sheet(item: $actionPrompt) { prompt in
                CommitActionPromptSheet(
                    prompt: prompt,
                    existingBranches: existingBranches,
                    existingTags: existingTags,
                    onRequest: onPromptRequest,
                    onCancel: onPromptCancel)
            }
            // #0359: the Delete Commit… confirmation. Return does nothing —
            // there is deliberately no `.keyboardShortcut(.defaultAction)`
            // on the destructive button, which must never sit one accidental
            // Return away from deleting history.
            .confirmationDialog(
                pendingDelete?.dialogTitle ?? "",
                isPresented: Binding(
                    get: { pendingDelete != nil },
                    set: { if !$0 { pendingDelete = nil } }),
                titleVisibility: .visible,
                presenting: pendingDelete
            ) { delete in
                Button("Delete Commit", role: .destructive) { onDeleteConfirmed(delete) }
                Button("Cancel", role: .cancel) { pendingDelete = nil }
            } message: { _ in
                Text(
                    "Its changes are removed from \(branchName ?? "HEAD"), and every newer commit is replayed without them."
                )
            }
            // #0359: a failed engine call names its typed refusal, with the
            // recovery sentence for the conflict and signing exit classes.
            .alert(
                actionFailure?.title ?? "",
                isPresented: Binding(
                    get: { actionFailure != nil },
                    set: { if !$0 { actionFailure = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(actionFailure?.message ?? "")
            }
    }
}

#Preview {
    ContentView()
}
