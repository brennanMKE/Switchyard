// BatchCPlainTextTests.swift — plain text for the history-rewrite and interactive commands (#0742).

import Foundation
import Testing
@testable import YardKit

private let oldOID = "1a2b3c4d5e6f708192a3b4c5d6e7f8091a2b3c4d"
private let newOID = "5d6e7f8091a2b3c4d5e6f708192a3b4c5d6e7f80"
private let baseOID = "9f8e7d6c5b4a39281706f5e4d3c2b1a0f9e8d7c6"
private let entry = "01JABCDEFGHJKMNPQRSTVWXYZ0"

/// Renders `payload` as the success envelope of `argv` through the real
/// output decision, and returns stdout without its trailing newline.
private func plain(_ argv: [String], _ payload: String) -> String {
    let stdout = #"{"schemaVersion":1,"ok":true,"result":\#(payload)}"#
    let rendered = PlainTextOutput.render(stdout: stdout, stderr: "", arguments: argv).stdout
    return rendered.hasSuffix("\n") ? String(rendered.dropLast()) : rendered
}

@Suite("plain text: history-rewrite and interactive commands")
struct BatchCPlainTextTests {

    @Test("reword names the commit, the new HEAD and the rewrite-diff entry")
    func reword() {
        let text = plain(["reword", oldOID, "--message", "New subject"],
                         #"{"head":"\#(newOID)","entryID":"\#(entry)"}"#)
        #expect(text == """
            Reworded 1a2b3c4
            HEAD is now 5d6e7f8
            See the rewrite: switchyard rewrite-diff \(entry)
            """)
    }

    @Test("reword with --message before the commit still finds the commit")
    func rewordFlagFirst() {
        let text = plain(["reword", "--message", "x", "HEAD~2"], #"{"head":"\#(newOID)"}"#)
        #expect(text == "Reworded HEAD~2\nHEAD is now 5d6e7f8")
    }

    @Test("drop")
    func drop() {
        let text = plain(["drop", "HEAD~1"], #"{"head":"\#(newOID)","entryID":"\#(entry)"}"#)
        #expect(text == "Dropped HEAD~1\nHEAD is now 5d6e7f8\nSee the rewrite: switchyard rewrite-diff \(entry)")
    }

    @Test("reorder names the reference and its side")
    func reorder() {
        let text = plain(["reorder", oldOID, "--before", baseOID], #"{"head":"\#(newOID)"}"#)
        #expect(text == "Moved 1a2b3c4 before 9f8e7d6\nHEAD is now 5d6e7f8")
        let after = plain(["reorder", "--after", "main~3", "abc1234"], #"{"head":"\#(newOID)"}"#)
        #expect(after == "Moved abc1234 after main~3\nHEAD is now 5d6e7f8")
    }

    @Test("revert and cherry-pick")
    func revertAndPick() {
        #expect(plain(["revert", oldOID], #"{"head":"\#(newOID)"}"#)
            == "Reverted 1a2b3c4\nHEAD is now 5d6e7f8")
        #expect(plain(["cherry-pick", "--sign", "topic"], #"{"head":"\#(newOID)"}"#)
            == "Picked topic\nHEAD is now 5d6e7f8")
    }

    @Test("merge: fast-forward and merge commit")
    func merge() {
        #expect(plain(["merge", "feature", "--ff-only"], #"{"head":"\#(newOID)","fastForwarded":true}"#)
            == "Fast-forward to feature\nHEAD is now 5d6e7f8")
        #expect(plain(["merge", "--no-ff", "--message", "m", "feature"],
                      #"{"head":"\#(newOID)","fastForwarded":false}"#)
            == "Merge made: feature into HEAD\nHEAD is now 5d6e7f8")
    }

    @Test("rebase-onto and set-tip")
    func rebaseAndSetTip() {
        #expect(plain(["rebase-onto", baseOID], #"{"head":"\#(newOID)","entryID":"\#(entry)"}"#)
            == "Rebased onto 9f8e7d6\nHEAD is now 5d6e7f8\nSee the rewrite: switchyard rewrite-diff \(entry)")
        #expect(plain(["set-tip", baseOID], #"{"head":"\#(newOID)"}"#) == "Branch tip set to 5d6e7f8")
    }

    @Test("split names both new commits")
    func split() {
        let text = plain(["split", oldOID, "h1", "--first", "a"],
                         #"{"first":"\#(newOID)","second":"\#(baseOID)","entryID":"\#(entry)"}"#)
        #expect(text == """
            Split 1a2b3c4 into 2 commits: 5d6e7f8, 9f8e7d6
            See the rewrite: switchyard rewrite-diff \(entry)
            """)
    }

    @Test("absorb: absorbed, left staged, dry run, nothing staged")
    func absorb() {
        let hunks = """
            [{"hunkID":"h1","path":"a.txt","leftStaged":false,"target":"\(oldOID)"},
             {"hunkID":"h2","path":"src/b.txt","leftStaged":true,"reason":"lines blame to more than one commit"}]
            """
        let text = plain(["absorb"],
                         #"{"hunks":\#(hunks),"head":"\#(newOID)","absorbed":1,"leftStaged":1,"entryID":"\#(entry)"}"#)
        #expect(text == """
            Absorbed 1 hunk, 1 left staged
              a.txt -> 1a2b3c4
              src/b.txt stays staged: lines blame to more than one commit
            HEAD is now 5d6e7f8
            See the rewrite: switchyard rewrite-diff \(entry)
            """)
        let dry = plain(["absorb", "--dry-run"], #"{"hunks":\#(hunks),"absorbed":0,"leftStaged":1}"#)
        #expect(dry == """
            Would absorb 1 hunk, 1 left staged
              a.txt -> 1a2b3c4
              src/b.txt stays staged: lines blame to more than one commit
            """)
        #expect(plain(["absorb"], #"{"hunks":[],"absorbed":0,"leftStaged":0}"#) == "Nothing to absorb")
    }

    @Test("rewrite-diff reads like git range-diff")
    func rewriteDiff() {
        let payload = """
            {"entryID":"\(entry)","source":"own","rewriteSource":"rebase",
             "ranges":{"base":"\(baseOID)","oldTip":"\(oldOID)","newTip":"\(newOID)"},
             "rows":[
              {"status":"identical","old":{"number":1,"oid":"\(oldOID)"},"new":{"number":1,"oid":"\(newOID)"},"subject":"first"},
              {"status":"modified","old":{"number":2,"oid":"\(baseOID)"},"new":{"number":2,"oid":"\(oldOID)"},"subject":"second"},
              {"status":"oldOnly","old":{"number":3,"oid":"\(newOID)"},"subject":"dropped"},
              {"status":"newOnly","new":{"number":3,"oid":"\(baseOID)"},"subject":"added"}]}
            """
        #expect(plain(["rewrite-diff", entry], payload) == """
            Rewrite \(entry) (rebase): 9f8e7d6..1a2b3c4 -> 9f8e7d6..5d6e7f8
            1:  1a2b3c4 = 1:  5d6e7f8 first
            2:  9f8e7d6 ! 2:  1a2b3c4 second
            3:  5d6e7f8 < -:  ------- dropped
            -:  ------- > 3:  9f8e7d6 added
            """)
    }

    @Test("review: the decision in words, the message, the comments, an amend's patch")
    func review() {
        let approved = plain(["review", "--staged", "--wait"], """
            {"decision":"approve","message":"Looks good","comments":[
              {"path":"a.txt","hunkID":"h1","line":12,"text":"rename this"},
              {"path":"b.txt","hunkID":"h2","text":"whole hunk"}]}
            """)
        #expect(approved == "Approved: Looks good\n  a.txt:12: rename this\n  b.txt: whole hunk")
        #expect(plain(["review", "HEAD~1..HEAD", "--wait"], #"{"decision":"reject","comments":[]}"#)
            == "Rejected")
        let amended = plain(["review", "--staged", "--wait"],
                            #"{"decision":"amend","comments":[],"editedPatch":"diff --git a/x b/x\n+y\n"}"#)
        #expect(amended == "Amended\n\ndiff --git a/x b/x\n+y")
    }

    @Test("ask: the chosen option, a note, or a decline")
    func ask() {
        #expect(plain(["ask", "Ship?", "--options", "Ship it,Wait"],
                      #"{"optionIndex":0,"optionText":"Ship it","message":"after lunch"}"#)
            == "Answered: Ship it\nNote: after lunch")
        #expect(plain(["ask", "Ship?", "--options", "a,b"], #"{"declined":true}"#) == "Declined")
    }

    @Test("resolve: per-path choices, cancelled, nothing to resolve")
    func resolve() {
        let text = plain(["resolve", "--wait"], """
            {"resolutions":[
              {"path":"a.txt","kind":"UU","choice":"useOurs"},
              {"path":"src/long.txt","kind":"UU","choice":"editedContent","editedContent":"x","note":"kept both lines"}]}
            """)
        #expect(text == """
            Resolved 2 paths
              a.txt         ours
              src/long.txt  edited — kept both lines
            """)
        #expect(plain(["resolve", "--wait"], #"{"cancelled":true}"#) == "Cancelled; nothing was staged")
        #expect(plain(["resolve", "--wait"], #"{"resolutions":[]}"#) == "Nothing to resolve")
    }

    @Test("watch: one line per event")
    func watch() {
        let zero = String(repeating: "0", count: 40)
        let line = { (event: String) in
            PlainTextOutput.renderStreamLine(event, arguments: ["watch"])
        }
        #expect(line(#"{"sequence":1,"kind":"journal_observed","payload":{"kind":"ref_updates","updates":[{"oldValue":"\#(oldOID)","newValue":"\#(newOID)","refName":"refs/heads/main"}]}}"#)
            == "#1 refs/heads/main 1a2b3c4 -> 5d6e7f8\n")
        #expect(line(#"{"sequence":2,"kind":"journal_observed","payload":{"kind":"ref_updates","updates":[{"oldValue":"\#(zero)","newValue":"\#(newOID)","refName":"refs/heads/topic"},{"oldValue":"\#(oldOID)","newValue":"\#(zero)","refName":"refs/heads/old"}]}}"#)
            == "#2 refs/heads/topic created at 5d6e7f8, refs/heads/old deleted\n")
        #expect(line(#"{"sequence":3,"kind":"journal_observed","payload":{"kind":"rewrites","source":"rebase","rewrites":[{"oldOid":"a","newOid":"b"},{"oldOid":"c","newOid":"d"}]}}"#)
            == "#3 rewrite (rebase): 2 commits\n")
        #expect(line(#"{"sequence":4,"kind":"app_event","payload":{"action":"commit"}}"#)
            == "#4 app: action: commit\n")
    }

    @Test("noop prints nothing")
    func noop() {
        let envelope = #"{"ok":true,"result":{},"schemaVersion":1}"#
        #expect(PlainTextOutput.render(stdout: envelope + "\n", stderr: "", arguments: ["noop"]).stdout == "")
    }

    @Test("--json selects the envelope, so the plain renderers never see it")
    func jsonSelected() {
        #expect(PlainTextOutput.wantsJSON(["reword", "--json", "x", "--message", "m"]))
        #expect(PlainTextOutput.wantsJSON(["noop", "--json"]))
        #expect(!PlainTextOutput.wantsJSON(["reword", "x", "--message", "--json"]))
    }

    @Test("an unexpected payload falls back to the generic rendering")
    func fallback() {
        #expect(RewordPlainText.render(PlainTextContext(command: "reword", result: .object([:]))) == nil)
        #expect(MergePlainText.render(PlainTextContext(command: "merge", result: .object(["head": .string("x")]))) == nil)
    }
}
