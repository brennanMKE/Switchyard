// HistorySearchResultsTests.swift — the search-result rows beside the map (#0631)

import Foundation
import Testing
import YardGit
import YardUI

private func entry(_ oid: String, _ message: String, author: String = "Ada Lovelace",
                   authorTime: Int? = nil) -> CommitLogEntry {
    CommitLogEntry(oid: oid, parents: [], author: author, refs: "", signatureStatus: .noSig,
                   message: message, trailers: [], authorTime: authorTime)
}

private let oidA = String(repeating: "a", count: 40)
private let oidB = String(repeating: "b", count: 40)
private let oidC = String(repeating: "c", count: 40)

@Test func aResultRowPrintsSubjectAuthorAndRelativeDate() {
    let now = Date(timeIntervalSince1970: 1_700_000_000)
    let row = HistorySearchResultRow(
        entry: entry(oidA, "Teach the engine\n\nBody line.\n", authorTime: 1_700_000_000 - 3 * 86_400),
        now: now)
    let formatter = RelativeDateTimeFormatter()
    formatter.unitsStyle = .abbreviated
    let expected = formatter.localizedString(
        for: Date(timeIntervalSince1970: 1_700_000_000 - 3 * 86_400), relativeTo: now)
    #expect(row.oid == oidA)
    #expect(row.id == oidA)
    #expect(row.subject == "Teach the engine")
    #expect(row.author == "Ada Lovelace")
    #expect(row.date == expected)
    #expect(row.accessibilityLabel == "Teach the engine, Ada Lovelace, \(expected)")
}

@Test func aResultRowWithoutAnAuthorTimeHasNoDate() {
    let row = HistorySearchResultRow(entry: entry(oidA, "s"))
    #expect(row.date == nil)
    #expect(row.accessibilityLabel == "s, Ada Lovelace")
}

/// The spikes find map nodes by "subject … by <author>"; a result row must
/// never match that query.
@Test func aResultRowsLabelIsNotTheMapNodesByForm() {
    let row = HistorySearchResultRow(entry: entry(oidA, "s", author: "Switchyard UI Test", authorTime: 0))
    #expect(!row.accessibilityLabel.contains("by Switchyard UI Test"))
}

@Test func resultRowsKeepTheMatchOrderAndSkipUnloadedCommits() {
    let entries = [oidA: entry(oidA, "first"), oidB: entry(oidB, "second"), oidC: entry(oidC, "third")]
    let rows = HistorySearchResultRow.rows(
        matchOids: [oidC, String(repeating: "d", count: 40), oidA], entriesByOid: entries)
    #expect(rows.map(\.oid) == [oidC, oidA])
    #expect(rows.map(\.subject) == ["third", "first"])
}

@Test func noMatchesIsNoRows() {
    #expect(HistorySearchResultRow.rows(matchOids: [], entriesByOid: [oidA: entry(oidA, "first")]).isEmpty)
}
