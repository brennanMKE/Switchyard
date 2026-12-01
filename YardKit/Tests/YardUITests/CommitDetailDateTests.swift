// CommitDetailDateTests.swift
//
// #0644: the Detail pane's id/author line shows the commit's author date,
// absolute, read from `CommitLogEntry.authorTime` (#0641). Public API, no
// @testable (#0116's failure class).

import Foundation
import Testing
import YardGit
import YardUI

private let enUS = Locale(identifier: "en_US")
private let utc = TimeZone(identifier: "UTC")!

@Test("the date label is the author time, abbreviated date and short time")
func dateLabelFormatsAuthorTime() {
    // 1700000000 is 2023-11-14 22:13:20 UTC. Foundation puts a narrow
    // no-break space (U+202F) before "PM" in en_US.
    #expect(CommitDetailView.dateLabel(authorTime: 1_700_000_000, locale: enUS, timeZone: utc)
            == "Nov 14, 2023 at 10:13\u{202F}PM")
}

@Test("the date label follows the time zone it is given")
func dateLabelUsesTimeZone() {
    let tokyo = TimeZone(identifier: "Asia/Tokyo")!
    #expect(CommitDetailView.dateLabel(authorTime: 1_700_000_000, locale: enUS, timeZone: tokyo)
            == "Nov 15, 2023 at 7:13\u{202F}AM")
}

@Test("an entry without an author time shows no date")
func dateLabelNilWithoutTime() {
    #expect(CommitDetailView.dateLabel(authorTime: nil) == nil)
}
