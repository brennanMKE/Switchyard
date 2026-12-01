// CommitDetailMetadataTests.swift
//
// #0636: the Detail pane's metadata rows -- trailers once, the signature row
// only for a signed commit. Public API, no @testable (#0116's failure class).

import Testing
import YardGit
import YardUI

private let coAuthor = "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
private let session = "Claude-Session: https://claude.ai/code/session_01DLzGn6W3StcTZhveTPp7JD"

@Test("a subject-plus-trailers message has an empty body, read through CommitLog from a real commit")
func subjectAndTrailersOnlyHaveNoBody() throws {
    // Screenshot 06's commit: "#0808 Work log: review row", a blank line, two
    // trailers, nothing else. Before #0636 the body rendered both trailers
    // again above the Trailers section.
    var repo = try FixtureRepository()
    defer { repo.destroy() }
    try repo.build([FixtureRepository.Commit(
        "a", message: "#0808 Work log: review row\n\n\(coAuthor)\n\(session)\n")])
    let entry = try #require(try CommitLog.run(path: repo.url.path, rangeArguments: ["-1"]).first)

    #expect(entry.trailers.map(\.description) == [coAuthor, session])
    #expect(CommitDetailView.bodyText(
        message: entry.message, subject: entry.subject, trailers: entry.trailers) == "")
}

@Test("a body paragraph survives and its trailer block is dropped")
func bodyKeptTrailerBlockDropped() {
    let trailers = [Trailer.parse(coAuthor)!]
    let message = "Subject\n\nWhy this changed.\n\n\(coAuthor)\n"
    #expect(CommitDetailView.bodyText(message: message, subject: "Subject", trailers: trailers)
            == "Why this changed.")
}

@Test("a message with no trailers keeps its whole body")
func noTrailersKeepsBody() {
    let message = "Subject\n\nFirst paragraph.\n\nSecond paragraph."
    #expect(CommitDetailView.bodyText(message: message, subject: "Subject", trailers: [])
            == "First paragraph.\n\nSecond paragraph.")
}

@Test("a lone paragraph that is not all trailers is kept")
func lonePlainParagraphKept() {
    let trailers = [Trailer.parse(coAuthor)!]
    let message = "Subject\n\nNot a trailer line\n\(coAuthor)"
    #expect(CommitDetailView.bodyText(message: message, subject: "Subject", trailers: trailers)
            == "Not a trailer line\n\(coAuthor)")
}

@Test("an unsigned commit has no signature row")
func unsignedHasNoSignatureRow() {
    #expect(CommitDetailView.signatureLabel(.noSig) == nil)
}

@Test("a signed commit names its signature")
func signedNamesItsSignature() {
    #expect(CommitDetailView.signatureLabel(.good) == "Good signature")
    #expect(CommitDetailView.signatureLabel(.bad) == "Bad signature")
    #expect(CommitDetailView.signatureLabel(.cannotCheck) == "Signature not checked")
}
