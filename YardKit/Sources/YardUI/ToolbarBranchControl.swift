// ToolbarBranchControl.swift
//
// #0633 (umbrella #0632, guide §11 decision 50): the toolbar names the
// checked-out branch and how it stands against its upstream —
// "main ▾  in sync with origin" — and Pull and Push carry the counts they
// would move ("Pull ↓3", "Push ↑2"). Clicking the branch opens a menu of
// local branches; choosing one switches to it through the same
// `RefAction.switchBranch` the sidebar uses, so Undo reverts it. The words
// are pure functions of `WhereAmI` so ToolbarBranchStatusTests reach them
// without a window; the arrows are #0634's sidebar badges.

import SwiftUI
import YardGit

/// The toolbar's branch title, its sync line and the network buttons'
/// titles, from `WhereAmI` alone.
public nonisolated enum ToolbarBranchStatus {

    /// The branch control's title: the branch, or what HEAD is instead.
    public static func title(for state: WhereAmI) -> String {
        if let branch = state.branch { return branch }
        return state.headOID.isEmpty ? "No commits yet" : "Detached at \(state.headOID)"
    }

    /// The secondary line beside the branch control, or `nil` when HEAD is
    /// not on a branch (the title already says so).
    ///
    /// The upstream is named by its remote alone ("in sync with origin")
    /// when the remote branch has the local branch's name — the usual
    /// case — and in full otherwise ("in sync with origin/trunk").
    public static func syncText(for state: WhereAmI, remotes: [String]) -> String? {
        guard let branch = state.branch else { return nil }
        guard let upstream = state.upstream else { return "no upstream" }
        let remote = remoteName(ofUpstream: upstream, remotes: remotes)
        let target = upstream == "\(remote)/\(branch)" ? remote : upstream
        let ahead = state.ahead ?? 0
        let behind = state.behind ?? 0
        let up = RepositorySidebarView.BranchBadge.ahead(ahead).text
        let down = RepositorySidebarView.BranchBadge.behind(behind).text
        switch (ahead, behind) {
        case (0, 0): return "in sync with \(target)"
        case (_, 0): return "\(up) ahead of \(target)"
        case (0, _): return "\(down) behind \(target)"
        default: return "\(up) \(down) diverged from \(target)"
        }
    }

    /// #0653: the status the toolbar shows — the counts alone ("↑1 ↓1",
    /// "↑2", "↓3"), "in sync" or "no upstream"; `nil` when detached. The
    /// sentence `syncText` stays its help and accessibility label.
    public static func compactSyncText(for state: WhereAmI) -> String? {
        guard state.branch != nil else { return nil }
        guard state.upstream != nil else { return "no upstream" }
        let ahead = state.ahead ?? 0
        let behind = state.behind ?? 0
        let up = RepositorySidebarView.BranchBadge.ahead(ahead).text
        let down = RepositorySidebarView.BranchBadge.behind(behind).text
        switch (ahead, behind) {
        case (0, 0): return "in sync"
        case (_, 0): return up
        case (0, _): return down
        default: return "\(up) \(down)"
        }
    }

    /// The remote an upstream such as `origin/main` belongs to: the longest
    /// configured remote name it starts with (a remote's name may contain a
    /// slash), else everything before its first slash.
    public static func remoteName(ofUpstream upstream: String, remotes: [String]) -> String {
        if let match = remotes.filter({ upstream.hasPrefix($0 + "/") }).max(by: { $0.count < $1.count }) {
            return match
        }
        return upstream.split(separator: "/", maxSplits: 1).first.map(String.init) ?? upstream
    }

    /// A network button's title with the count it would move: "Pull ↓3"
    /// when the branch is behind, "Push ↑2" when ahead, the plain title
    /// otherwise (and always for Fetch).
    public static func buttonTitle(_ operation: RemoteOperation, for state: WhereAmI?) -> String {
        switch operation {
        case .fetch:
            return operation.title
        case .pull:
            guard let behind = state?.behind, behind > 0 else { return operation.title }
            return "\(operation.title) \(RepositorySidebarView.BranchBadge.behind(behind).text)"
        case .push:
            guard let ahead = state?.ahead, ahead > 0 else { return operation.title }
            return "\(operation.title) \(RepositorySidebarView.BranchBadge.ahead(ahead).text)"
        }
    }

    /// The branch menu's rows: every local branch, by name.
    public static func menuBranches(_ context: RefActionContext) -> [String] {
        context.localBranches.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}

/// #0633: the toolbar's branch control — a menu titled with the branch.
/// #0794: the menu alone; how the branch stands against its upstream is
/// `ToolbarBranchStatusText`, a toolbar item of its own with no glass, and
/// the menu's first row says it in full.
struct ToolbarBranchControl: View {
    let state: WhereAmI?
    let remotes: [String]
    /// `nil` until the sidebar's refs have loaded; the menu is disabled.
    let context: RefActionContext?
    let onSwitch: (String) -> Void

    var body: some View {
        Menu {
            if let state, let sentence = ToolbarBranchStatus.syncText(for: state, remotes: remotes) {
                Section {
                    Text("\(ToolbarBranchStatus.title(for: state)) · \(sentence)")
                }
            }
            if let context {
                Section("Switch to Branch") {
                    ForEach(ToolbarBranchStatus.menuBranches(context), id: \.self) { name in
                        let reason = RefActionRules.switchReason(branch: name, context)
                        Button {
                            onSwitch(name)
                        } label: {
                            if name == context.currentBranch {
                                Label(name, systemImage: "checkmark")
                            } else {
                                Text(name)
                            }
                        }
                        .disabled(reason != nil)
                        .help(reason ?? "Switch to “\(name)”")
                    }
                }
            }
        } label: {
            Label(state.map(ToolbarBranchStatus.title(for:)) ?? "No repository",
                  systemImage: "arrow.triangle.branch")
                .labelStyle(.titleAndIcon)
        }
        .fixedSize()
        .help(context == nil ? "No repository is open." : "Switch to another branch")
        .disabled(context == nil)
        .accessibilityIdentifier("toolbar-branch")
    }
}

/// #0794: how the checked-out branch stands against its upstream, as plain
/// secondary text beside the branch control: "in sync", "↑2", "↓3",
/// "↑1 ↓1" or "no upstream". It is a status, not a control, so ContentView
/// gives its toolbar item no glass. The sentence ("↑1 ↓1 diverged from
/// origin") is the help and the accessibility label, as since #0653. The
/// colour is semantic (`.secondary`), so it follows Light and Dark.
struct ToolbarBranchStatusText: View {
    /// What `ToolbarLayout.statusText(for:remotes:)` returned.
    let shown: String
    /// `ToolbarBranchStatus.syncText(for:remotes:)`, else `shown`.
    let sentence: String

    var body: some View {
        Text(shown)
            .font(.callout)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, ToolbarLayout.statusHorizontalPadding)
            .help(sentence)
            .accessibilityLabel(sentence)
            .accessibilityIdentifier("toolbar-branch-status")
    }
}
