// BatchAPlainTextTests.swift — tailored plain text for the read commands (#0742 batch A).

import Foundation
import Testing
@testable import YardKit

private func render(_ command: String, _ payload: String, arguments: [String] = []) throws -> String? {
    let result = try #require(JSONValue.parse(Data(payload.utf8)))
    let renderer = try #require(PlainTextRegistry.renderer(for: command))
    return renderer.render(PlainTextContext(command: command, arguments: arguments, result: result))
}

@Suite("plain text: read commands")
struct BatchAPlainTextTests {

    @Test("status: git status -s codes, renames, untracked; empty is a clean tree")
    func status() throws {
        let text = try render("status", #"""
            {"entries":[
              {"path":"staged.txt","staged":"M","worktree":"."},
              {"path":"edited.txt","staged":".","worktree":"M"},
              {"path":"new.txt","staged":"R","worktree":".","originalPath":"old.txt"},
              {"path":"clash.txt","staged":"U","worktree":"U"},
              {"path":"notes.md","staged":"?","worktree":"?"}
            ]}
            """#)
        #expect(text == """
            M  staged.txt
             M edited.txt
            R  new.txt -> old.txt
            UU clash.txt
            ?? notes.md
            """)
        #expect(try render("status", #"{"entries":[]}"#) == "nothing to commit, working tree clean")
    }

    @Test("log: short sha, refs, subject; empty is no commits")
    func log() throws {
        let text = try render("log", #"""
            [{"oid":"a1b2c3d4e5f60718293a4b5c6d7e8f9012345678","parents":[],"author":"Ada",
              "refs":"HEAD -> main, tag: v1","signatureStatus":"noSig",
              "message":"\nAdd the toolbar\n\nBody text","trailers":[]},
             {"oid":"e4f5a6b7c8d9","parents":[],"author":"Ada","refs":"",
              "signatureStatus":"good","message":"Fix the sidebar","trailers":[]}]
            """#)
        #expect(text == """
            a1b2c3d (HEAD -> main, tag: v1) Add the toolbar
            e4f5a6b Fix the sidebar
            """)
        #expect(try render("log", "[]") == "no commits")
    }

    @Test("wt: aligned paths, short head, branch or detached, flags")
    func wt() throws {
        let text = try render("wt", #"""
            [{"path":"/repo","head":"a1b2c3d4e5","branch":"refs/heads/main","locked":false,
              "bare":false,"detached":false,"prunable":false,"isMainWorktree":true},
             {"path":"/repo-feature","head":"e4f5a6b7c8","branch":"refs/heads/feature","locked":true,
              "bare":false,"detached":false,"prunable":false,"isMainWorktree":false},
             {"path":"/repo-x","head":"0a1b2c3d4e","locked":false,
              "bare":false,"detached":true,"prunable":true,"isMainWorktree":false}]
            """#)
        #expect(text == """
            /repo         a1b2c3d [main]
            /repo-feature e4f5a6b [feature] locked
            /repo-x       0a1b2c3 (detached HEAD) prunable
            """)
        #expect(try render("wt", "[]") == "no worktrees")
    }

    @Test("wt where: aligned labels, absent fields omitted")
    func wtWhere() throws {
        let text = try render("wt where", #"""
            {"worktreeName":"feature","path":"/repo-feature","gitDir":"/repo/.git/worktrees/feature",
             "commonDir":"/repo/.git","mainWorktreePath":"/repo"}
            """#)
        #expect(text == """
            worktree:       feature
            path:           /repo-feature
            git dir:        /repo/.git/worktrees/feature
            common dir:     /repo/.git
            main worktree:  /repo
            """)
        #expect(try render("wt where", #"{"gitDir":"/r/.git","commonDir":"/r/.git"}"#) == """
            git dir:     /r/.git
            common dir:  /r/.git
            """)
    }

    @Test("hunks: per-file blocks with hunk ids and headers; binary; empty is no changes")
    func hunks() throws {
        let text = try render("hunks", #"""
            [{"path":"src/a.swift","isBinary":false,"headerText":"diff --git",
              "hunks":[{"id":"3f2a1b","path":"src/a.swift","oldStart":1,"oldCount":2,"newStart":1,
                        "newCount":3,"header":"@@ -1,2 +1,3 @@ func a()","body":["+x"]},
                       {"id":"9c8d7e","path":"src/a.swift","oldStart":10,"oldCount":1,"newStart":11,
                        "newCount":1,"header":"@@ -10 +11 @@","body":["-y","+z"]}]},
             {"path":"new.bin","oldPath":"old.bin","isBinary":true,"headerText":"","hunks":[]},
             {"path":"run.sh","oldMode":"100644","newMode":"100755","isBinary":false,
              "headerText":"","hunks":[]}]
            """#)
        #expect(text == """
            src/a.swift
              3f2a1b  @@ -1,2 +1,3 @@ func a()
              9c8d7e  @@ -10 +11 @@
            new.bin (renamed from old.bin)
              binary
            run.sh
              mode 100644 -> 100755
            """)
        #expect(try render("hunks", "[]") == "no changes")
    }

    @Test("graph: lanes as * and |, short sha; empty is no commits")
    func graph() throws {
        let text = try render("graph", #"""
            [{"oid":"m000000000","parents":["a000000000","b000000000"],"lane":0,"parentLanes":[0,1]},
             {"oid":"b000000000","parents":["c000000000"],"lane":1,"parentLanes":[1]},
             {"oid":"a000000000","parents":["c000000000"],"lane":0,"parentLanes":[0]},
             {"oid":"c000000000","parents":[],"lane":0,"parentLanes":[]}]
            """#)
        #expect(text == """
            * m000000
            | * b000000
            * | a000000
            * c000000
            """)
        #expect(try render("graph", "[]") == "no commits")
    }

    @Test("conflicts: git status words, rerere replay marked; empty is no conflicts")
    func conflicts() throws {
        let text = try render("conflicts", #"""
            {"files":[{"path":"src/a.swift","kind":"UU","base":{"oid":"1","mode":"100644"}},
                      {"path":"README.md","kind":"UD"}],
             "rerereReplayed":["README.md"]}
            """#)
        #expect(text == """
            both modified:   src/a.swift
            deleted by them: README.md  (rerere replayed)
            """)
        #expect(try render("conflicts", #"{"files":[],"rerereReplayed":[]}"#) == "no conflicts")
    }

    @Test("verify: verdict with format, signer and key; unsigned; cannot check carries the reason")
    func verify() throws {
        let good = try render("verify", #"""
            {"state":{"code":"good"},"format":"ssh","signer":"Ada <ada@example.com>","key":"SHA256:abc"}
            """#)
        #expect(good == """
            Good signature (ssh)
            signer: Ada <ada@example.com>
            key: SHA256:abc
            """)
        #expect(try render("verify", #"{"state":{"code":"noSignature"},"format":"none"}"#) == "No signature")
        #expect(try render("verify", #"{"state":{"code":"cannotCheck","reason":"no key"},"format":"openpgp"}"#)
            == "Cannot check signature (openpgp): no key")
    }

    @Test("blame: git blame columns, boundary caret, date in the author's zone")
    func blame() throws {
        let text = try render("blame", #"""
            {"path":"a.swift","revision":"HEAD","lines":[
              {"oid":"a1b2c3d4e5f6","finalLine":1,"originalLine":1,"originalPath":"a.swift",
               "author":"Ada Lovelace","authorEmail":"a@x","authorTime":1704153600,"authorTimeZone":"-0800",
               "summary":"s","isBoundary":false,"content":"import Foundation"},
              {"oid":"e4f5a6b7c8d9","finalLine":10,"originalLine":2,"originalPath":"a.swift",
               "author":"Grace","authorEmail":"g@x","authorTime":1704153600,"authorTimeZone":"+0000",
               "summary":"s","isBoundary":true,"content":"}"}]}
            """#)
        #expect(text == """
            a1b2c3d4 (Ada Lovelace 2024-01-01  1) import Foundation
            ^e4f5a6b (Grace        2024-01-02 10) }
            """)
        #expect(try render("blame", #"{"path":"a","lines":[]}"#) == "no lines")
    }

    @Test("file-history: sha, date, status, author, subject, rename; empty names the path")
    func fileHistory() throws {
        let text = try render("file-history", #"""
            {"path":"New.swift","revision":"HEAD","commits":[
              {"oid":"a1b2c3d4e5","author":"Ada Lovelace","authorTime":1704153600,"subject":"Tidy",
               "status":"M","path":"New.swift"},
              {"oid":"e4f5a6b7c8","author":"Grace","authorTime":1703894400,"subject":"Rename",
               "status":"R","path":"New.swift","previousPath":"Old.swift"}]}
            """#)
        #expect(text == """
            a1b2c3d 2024-01-02 M Ada Lovelace  Tidy
            e4f5a6b 2023-12-30 R Grace         Rename  (from Old.swift)
            """)
        #expect(try render("file-history", #"{"path":"x.txt","revision":"HEAD","commits":[]}"#)
            == "no commits changed x.txt")
    }

    @Test("rerere: enabled line, one line per conflict with replayed paths marked; empty")
    func rerere() throws {
        let text = try render("rerere", #"""
            {"enabled":true,"entries":[
              {"conflictID":"1a2b3c4d5e6f","state":"recorded","paths":["src/a.swift","src/b.swift"],
               "replayedPaths":["src/a.swift"]},
              {"conflictID":"5e6f7a8b9c0d","state":"known","paths":[],"replayedPaths":[]}]}
            """#)
        #expect(text == """
            rerere enabled
            recorded  1a2b3c4d  src/a.swift (replayed), src/b.swift
            known     5e6f7a8b
            """)
        #expect(try render("rerere", #"{"enabled":false,"entries":[]}"#) == """
            rerere disabled
            no recorded resolutions
            """)
    }

    @Test("an unexpected shape falls back to the generic rendering (nil)")
    func unexpectedShape() throws {
        #expect(try render("status", "[]") == nil)
        #expect(try render("log", #"{"x":1}"#) == nil)
        #expect(try render("verify", #"{"x":1}"#) == nil)
    }
}
