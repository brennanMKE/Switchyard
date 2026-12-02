// ToolbarBranchStatusTests.swift — the toolbar's branch control and counts (#0633)
//
// Imports YardUI without `@testable`: everything asserted is public, the
// access level the app target sees.

import Testing
import YardGit
import YardUI

@Suite("ToolbarBranchStatus")
struct ToolbarBranchStatusTests {

    private func state(
        branch: String? = "main",
        upstream: String? = "origin/main",
        ahead: Int? = 0,
        behind: Int? = 0,
        headOID: String = "a1b2c3d"
    ) -> WhereAmI {
        WhereAmI(
            branch: branch, upstream: upstream, ahead: ahead, behind: behind,
            isMidRebase: false, isMidMerge: false, isMidCherryPick: false,
            isMidRevert: false, stashCount: 0, untrackedCount: 0, unstagedCount: 0,
            stagedCount: 0, hasConflicts: false, conflictCount: 0,
            headOID: headOID, rawHead: headOID)
    }

    @Test func theTitleIsTheBranchOrWhatHeadIsInstead() {
        #expect(ToolbarBranchStatus.title(for: state()) == "main")
        #expect(ToolbarBranchStatus.title(for: state(branch: nil, upstream: nil)) == "Detached at a1b2c3d")
        #expect(ToolbarBranchStatus.title(for: state(branch: nil, upstream: nil, headOID: "")) == "No commits yet")
    }

    @Test func theSyncLineNamesTheRemoteWhenTheBranchNamesMatch() {
        let remotes = ["origin"]
        #expect(ToolbarBranchStatus.syncText(for: state(), remotes: remotes) == "in sync with origin")
        #expect(ToolbarBranchStatus.syncText(for: state(ahead: 2), remotes: remotes) == "↑2 ahead of origin")
        #expect(ToolbarBranchStatus.syncText(for: state(behind: 3), remotes: remotes) == "↓3 behind origin")
        #expect(ToolbarBranchStatus.syncText(for: state(ahead: 1, behind: 4), remotes: remotes)
                == "↑1 ↓4 diverged from origin")
    }

    @Test func theSyncLineNamesTheWholeUpstreamWhenItsBranchDiffers() {
        #expect(ToolbarBranchStatus.syncText(for: state(upstream: "origin/trunk"), remotes: ["origin"])
                == "in sync with origin/trunk")
    }

    @Test func theSyncLineSaysNoUpstreamAndNothingWhenDetached() {
        #expect(ToolbarBranchStatus.syncText(for: state(upstream: nil, ahead: nil, behind: nil), remotes: [])
                == "no upstream")
        #expect(ToolbarBranchStatus.syncText(for: state(branch: nil, upstream: nil), remotes: []) == nil)
    }

    @Test func theRemoteIsTheLongestConfiguredPrefix() {
        #expect(ToolbarBranchStatus.remoteName(ofUpstream: "team/a/main", remotes: ["team", "team/a"]) == "team/a")
        #expect(ToolbarBranchStatus.remoteName(ofUpstream: "origin/main", remotes: []) == "origin")
        // A remote whose name holds a slash still reads as the short form.
        #expect(ToolbarBranchStatus.syncText(
            for: state(upstream: "team/a/main"), remotes: ["team", "team/a"]) == "in sync with team/a")
    }

    @Test func pullAndPushCarryTheirCounts() {
        let diverged = state(ahead: 2, behind: 3)
        #expect(ToolbarBranchStatus.buttonTitle(.pull, for: diverged) == "Pull ↓3")
        #expect(ToolbarBranchStatus.buttonTitle(.push, for: diverged) == "Push ↑2")
        #expect(ToolbarBranchStatus.buttonTitle(.fetch, for: diverged) == "Fetch")
    }

    @Test func aZeroOrUnknownCountShowsThePlainTitle() {
        #expect(ToolbarBranchStatus.buttonTitle(.pull, for: state()) == "Pull")
        #expect(ToolbarBranchStatus.buttonTitle(.push, for: state()) == "Push")
        #expect(ToolbarBranchStatus.buttonTitle(.push, for: state(upstream: nil, ahead: nil, behind: nil)) == "Push")
        #expect(ToolbarBranchStatus.buttonTitle(.pull, for: nil) == "Pull")
    }

    @Test func theMenuListsEveryLocalBranchInNaturalOrder() {
        let context = RefActionContext(
            currentBranch: "main", heldElsewhere: [:],
            localBranches: ["topic-10", "main", "topic-9", "Feature"],
            operationInProgress: nil, isBusy: false)
        #expect(ToolbarBranchStatus.menuBranches(context) == ["Feature", "main", "topic-9", "topic-10"])
    }
}
