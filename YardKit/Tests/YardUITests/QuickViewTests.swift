// QuickViewTests.swift
//
// #0608 (umbrella #0605, guide §11 decision 50): Space on the map shows the
// selected commit's Quick View in the main window. Which commit it shows,
// which Space presses toggle it, and the bubble button's tooltip. Public API,
// no @testable.

import SwiftUI
import Testing
import YardGit
import YardUI

private let older = CommitLogEntry(
    oid: "1111111111111111111111111111111111111111", parents: [], author: "A", refs: "",
    signatureStatus: .noSig, message: "older commit\n\nIts body.", trailers: [])
private let newer = CommitLogEntry(
    oid: "2222222222222222222222222222222222222222", parents: [older.oid], author: "B", refs: "",
    signatureStatus: .noSig, message: "newer commit", trailers: [])

@Test func quickViewShowsTheSelectedCommitWhileOpen() throws {
    let shown = try #require(QuickViewRules.shown(
        isOpen: true, selection: older.oid, history: [newer, older], repositoryPath: "/repo"))
    #expect(shown.entry.oid == older.oid)
    #expect(shown.target == CommitChangesTarget(repositoryPath: "/repo", oid: older.oid, subject: "older commit"))
}

@Test func quickViewFollowsTheSelectionWhenItSteps() throws {
    let shown = try #require(QuickViewRules.shown(
        isOpen: true, selection: newer.oid, history: [newer, older], repositoryPath: "/repo"))
    #expect(shown.target.oid == newer.oid)
    #expect(shown.target.subject == "newer commit")
}

@Test func closedOrWithNothingToShowTheMapIsVisible() {
    #expect(QuickViewRules.shown(isOpen: false, selection: older.oid, history: [older], repositoryPath: "/repo") == nil)
    #expect(QuickViewRules.shown(isOpen: true, selection: nil, history: [older], repositoryPath: "/repo") == nil)
    #expect(QuickViewRules.shown(isOpen: true, selection: newer.oid, history: [older], repositoryPath: "/repo") == nil)
    #expect(QuickViewRules.shown(isOpen: true, selection: older.oid, history: [older], repositoryPath: nil) == nil)
}

@Test func aBareSpaceTogglesQuickView() {
    #expect(BranchMapKeys.togglesQuickView([]))
    #expect(BranchMapKeys.togglesQuickView(.capsLock))
}

@Test func aModifiedSpacePassesThrough() {
    #expect(!BranchMapKeys.togglesQuickView(.command))
    #expect(!BranchMapKeys.togglesQuickView(.option))
    #expect(!BranchMapKeys.togglesQuickView(.control))
    #expect(!BranchMapKeys.togglesQuickView(.shift))
}

@Test func theBubblesQuickViewButtonNamesSpace() throws {
    let items = BranchMapBubbleActions.items([], quickView: true)
    let quickView = try #require(items.first { $0.kind == .quickView })
    #expect(quickView.help == "Show this commit’s changes here (Space)")
}
