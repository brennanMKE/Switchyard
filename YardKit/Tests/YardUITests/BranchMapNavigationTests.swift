// BranchMapNavigationTests.swift
//
// #0607: ← and → move the map's selection to the nearest commit, by row,
// in the next lane on that side that has one; nothing at the edge.

import Testing
import YardUI

private typealias Node = BranchMapLayout.Node

/// Lane 0: rows 0, 2, 6. Lane 1: rows 0, 1. Lane 2 has no commit (a stub
/// lane). Lane 3: rows 3, 5.
private let nodes: [Node] = [
    Node(oid: "a0", lane: 0, row: 0), Node(oid: "a2", lane: 0, row: 2), Node(oid: "a6", lane: 0, row: 6),
    Node(oid: "b0", lane: 1, row: 0), Node(oid: "b1", lane: 1, row: 1),
    Node(oid: "d3", lane: 3, row: 3), Node(oid: "d5", lane: 3, row: 5),
]

private func from(_ oid: String, _ step: Int) -> String? {
    let current = nodes.first { $0.oid == oid }!
    return BranchMapNavigation.neighbour(of: current, step: step, in: nodes)?.oid
}

@Test func rightSelectsTheSameRowInTheNextLane() {
    #expect(from("a0", 1) == "b0")
}

@Test func leftSelectsTheSameRowInThePreviousLane() {
    #expect(from("b0", -1) == "a0")
}

@Test func theNearestRowWinsWhenTheRowIsEmpty() {
    // a6 → lane 1 has rows 0 and 1: row 1 is nearer.
    #expect(from("a6", 1) == "b1")
    // d5 → lane 1 (lane 2 is empty): rows 0 and 1, row 1 is nearer.
    #expect(from("d5", -1) == "b1")
}

@Test func aTieGoesToTheUpperRow() {
    // b1 → lane 0 has rows 0 and 2, both one away: row 0, the newer.
    #expect(from("b1", -1) == "a0")
}

@Test func aLaneWithNoCommitIsSkipped() {
    #expect(from("b0", 1) == "d3")
    #expect(from("d3", -1) == "b1")
}

@Test func nothingHappensAtTheEdge() {
    #expect(from("a0", -1) == nil)
    #expect(from("a6", -1) == nil)
    #expect(from("d5", 1) == nil)
}

@Test func aLoneCommitHasNoNeighbour() {
    let only = Node(oid: "x", lane: 0, row: 0)
    #expect(BranchMapNavigation.neighbour(of: only, step: 1, in: [only]) == nil)
    #expect(BranchMapNavigation.neighbour(of: only, step: -1, in: [only]) == nil)
}
