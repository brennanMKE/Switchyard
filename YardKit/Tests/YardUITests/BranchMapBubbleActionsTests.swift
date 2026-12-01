// BranchMapBubbleActionsTests.swift — the bubble's buttons (#0615)
//
// Fixup, Squash, Edit Message and Quick View on the selected commit's
// bubble: enabled exactly when the Commit menu's item is, the tooltip names
// the shortcut or the disabled reason, and F alone fires Fixup.

import SwiftUI
import Testing
import YardUI

/// A commit `index` deep on `stack`'s first-parent chain, nothing else odd.
private func states(chainIndex: Int?, isBusy: Bool = false) -> [CommitActionState] {
    CommitActionRules.states(for: CommitActionContext(
        oid: "c", isMerge: false, isRoot: false, chainIndex: chainIndex, parentIsRoot: false,
        parentIsMerge: false, mergeAbove: false, branchName: "stack", hasStagedChanges: false,
        operationInProgress: nil, isBusy: isBusy))
}

private func item(_ kind: BranchMapBubbleActions.Kind, in items: [BranchMapBubbleActions.Item]) throws
    -> BranchMapBubbleActions.Item {
    try #require(items.first { $0.kind == kind })
}

@Test func theBubbleOffersFixupSquashEditMessageAndQuickViewInThatOrder() {
    let items = BranchMapBubbleActions.items(states(chainIndex: 0), quickView: true)
    #expect(items.map(\.title) == ["Fixup", "Squash", "Edit Message", "Quick View"])
    #expect(items.map(\.kind) == [.commit(.fixupIntoParent), .commit(.squashIntoParent),
                                  .commit(.editMessage), .quickView])
    #expect(items.map(\.identifier) == ["map-bubble-fixupIntoParent", "map-bubble-squashIntoParent",
                                        "map-bubble-editMessage", "map-bubble-quickView"])
    #expect(items.allSatisfy { $0.isEnabled })
}

@Test func withoutAWayToOpenChangesThereIsNoQuickView() {
    let items = BranchMapBubbleActions.items(states(chainIndex: 0), quickView: false)
    #expect(!items.contains { $0.kind == .quickView })
    #expect(items.count == 3)
}

@Test func eachButtonIsEnabledExactlyWhenItsMenuItemIs() throws {
    // Two below the tip: Fixup and Edit Message are allowed, Squash is not.
    let below = states(chainIndex: 2)
    let items = BranchMapBubbleActions.items(below, quickView: true)
    for action in BranchMapBubbleActions.commitActions {
        let menu = try #require(below.first { $0.action == action })
        let button = try item(.commit(action), in: items)
        #expect(button.isEnabled == menu.isEnabled)
    }
    let squash = try item(.commit(.squashIntoParent), in: items)
    #expect(!squash.isEnabled)
    #expect(squash.help == "Squash with Parent… — Only the newest commit on “stack” can be folded into its parent")
    let fixup = try item(.commit(.fixupIntoParent), in: items)
    #expect(fixup.isEnabled)
}

@Test func offTheBranchEveryRewriteIsDisabledWithTheMenusReason() throws {
    let items = BranchMapBubbleActions.items(states(chainIndex: nil), quickView: true)
    let fixup = try item(.commit(.fixupIntoParent), in: items)
    #expect(!fixup.isEnabled)
    #expect(fixup.help == "Fixup with Parent — Only commits in “stack”’s own history can be rewritten")
    let quickView = try item(.quickView, in: items)
    #expect(quickView.isEnabled)
}

@Test func aMissingStateIsDisabled() {
    let items = BranchMapBubbleActions.items([], quickView: false)
    #expect(items.count == 3)
    #expect(items.allSatisfy { !$0.isEnabled })
}

@Test func theTooltipNamesTheShortcutAndFixupsBareF() throws {
    let items = BranchMapBubbleActions.items(states(chainIndex: 0), quickView: true)
    let fixup = try item(.commit(.fixupIntoParent), in: items)
    let squash = try item(.commit(.squashIntoParent), in: items)
    let editMessage = try item(.commit(.editMessage), in: items)
    #expect(fixup.help == "Fixup with Parent (F or ⌥⌘F)")
    #expect(squash.help == "Squash with Parent… (⌥⇧⌘F)")
    #expect(editMessage.help == "Edit Message… (⌥⌘E)")
}

@Test func bareFFiresFixupAndAModifiedFDoesNot() {
    #expect(BranchMapKeys.firesFixup([]))
    #expect(BranchMapKeys.firesFixup(.capsLock))
    #expect(!BranchMapKeys.firesFixup([.command, .option]))
    #expect(!BranchMapKeys.firesFixup(.command))
    #expect(!BranchMapKeys.firesFixup(.option))
    #expect(!BranchMapKeys.firesFixup(.control))
    #expect(!BranchMapKeys.firesFixup(.shift))
    #expect(BranchMapKeys.fixupCharacters.contains("f"))
    #expect(BranchMapKeys.fixupCharacters.contains("F"))
    #expect(!BranchMapKeys.fixupCharacters.contains("g"))
}
