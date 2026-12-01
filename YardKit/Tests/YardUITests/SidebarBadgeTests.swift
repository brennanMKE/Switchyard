// SidebarBadgeTests.swift
//
// #0634 pins the sidebar's compact branch badges (`branchBadges`: ↑2, ↓3,
// merged -- never "in sync", "not merged" or "unknown") and the Tags
// section's "newest five, then Show N more" rule (`sortedTags`,
// `visibleTags`).
//
// Imports YardUI WITHOUT `@testable`, matching this target's idiom (see
// BranchStatusTextTests.swift): the pinned members are `public`.

import Testing
import YardGit
import YardUI

private let topic = RefSnapshot.Entry(name: "refs/heads/topic", oid: String(repeating: "a", count: 40))

private func badges(
    ahead: Int?, behind: Int?, upstreamGone: Bool = false,
    defaultAhead: Int? = nil, defaultBehind: Int? = nil,
    content: [String: BranchStatus.MergedState]? = nil
) -> [RepositorySidebarView.BranchBadge] {
    let row = BranchStatus.Row(
        ref: "refs/heads/topic", upstream: "refs/remotes/origin/topic", upstreamGone: upstreamGone,
        baseline: .upstream("refs/remotes/origin/topic"), ahead: ahead, behind: behind,
        defaultAhead: defaultAhead, defaultBehind: defaultBehind)
    return RepositorySidebarView.branchBadges(
        for: topic, report: BranchStatus.Report(defaultBranch: "main", rows: [row]), content: content)
}

@Test("ahead and behind are one badge each, ahead first")
func aheadAndBehindBadges() {
    #expect(badges(ahead: 2, behind: 3) == [.ahead(2), .behind(3)])
    #expect(badges(ahead: 2, behind: 3).map(\.text) == ["↑2", "↓3"])
    #expect(badges(ahead: 0, behind: 4).map(\.text) == ["↓4"])
    #expect(badges(ahead: 1, behind: 0).map(\.text) == ["↑1"])
}

@Test("in sync shows no badge")
func inSyncShowsNoBadge() {
    #expect(badges(ahead: 0, behind: 0).isEmpty)
}

@Test("merged is a badge; not merged and unknown are not")
func onlyMergedIsABadge() {
    // Behind the default with nothing ahead: merged by ancestry.
    #expect(badges(ahead: 0, behind: 0, defaultAhead: 0, defaultBehind: 3) == [.merged])
    #expect(badges(ahead: 0, behind: 0, defaultAhead: 0, defaultBehind: 3).map(\.text) == ["merged"])
    // Ahead of the default, content pass answered not merged / unknown / pending.
    #expect(badges(ahead: 0, behind: 0, defaultAhead: 2, defaultBehind: 0,
                   content: ["refs/heads/topic": .notMerged]).isEmpty)
    #expect(badges(ahead: 0, behind: 0, defaultAhead: 2, defaultBehind: 0,
                   content: ["refs/heads/topic": .unknown]).isEmpty)
    #expect(badges(ahead: 0, behind: 0, defaultAhead: 2, defaultBehind: 0).isEmpty)
}

@Test("no status read, or no row for the ref: no badges")
func noReportNoBadges() {
    #expect(RepositorySidebarView.branchBadges(for: topic, report: nil, content: nil).isEmpty)
    let other = RefSnapshot.Entry(name: "refs/heads/other", oid: "b")
    let row = BranchStatus.Row(
        ref: "refs/heads/topic", upstream: nil, upstreamGone: false,
        baseline: .defaultBranch("main"), ahead: 1, behind: 0, defaultAhead: 1, defaultBehind: 0)
    #expect(RepositorySidebarView.branchBadges(
        for: other, report: BranchStatus.Report(defaultBranch: "main", rows: [row]), content: nil).isEmpty)
}

private func tagEntries(_ names: [String]) -> [RefSnapshot.Entry] {
    names.map { RefSnapshot.Entry(name: "refs/tags/" + $0, oid: "c") }
}

@Test("tags sort newest version first, numerically")
func tagsSortNewestFirst() {
    let sorted = RepositorySidebarView.sortedTags(tagEntries(["v1.2.0", "v1.10.0", "v1.9.0", "v0.1"]))
    #expect(sorted.map(\.name) == ["refs/tags/v1.10.0", "refs/tags/v1.9.0", "refs/tags/v1.2.0", "refs/tags/v0.1"])
}

@Test("Tags lists five, then hides the rest behind Show N more")
func tagsShowFiveThenMore() {
    #expect(RepositorySidebarView.tagsShownCollapsed == 5)
    let seven = tagEntries((1...7).map { "t\($0)" })
    let collapsed = RepositorySidebarView.visibleTags(seven, showAll: false)
    #expect(collapsed.shown.map(\.name) == seven.prefix(5).map(\.name))
    #expect(collapsed.hidden == 2)
    let all = RepositorySidebarView.visibleTags(seven, showAll: true)
    #expect(all.shown.count == 7)
    #expect(all.hidden == 0)
}

@Test("five or fewer tags: every tag, nothing hidden")
func fiveTagsHideNothing() {
    let five = tagEntries((1...5).map { "t\($0)" })
    let visible = RepositorySidebarView.visibleTags(five, showAll: false)
    #expect(visible.shown.count == 5)
    #expect(visible.hidden == 0)
}
