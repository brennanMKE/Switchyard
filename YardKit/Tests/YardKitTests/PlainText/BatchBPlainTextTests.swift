// BatchBPlainTextTests.swift — plain text for the everyday write commands (#0742 batch B).

import Foundation
import Testing
@testable import YardKit

/// Renders `payload` (the envelope's `result`) for `command` run with `arguments`
/// through the registry, exactly as `PlainTextOutput.render` would.
private func text(_ command: String, _ arguments: [String] = [], _ payload: String) throws -> String? {
    let result = try #require(JSONValue.parse(Data(payload.utf8)))
    let context = PlainTextContext(command: command, arguments: [command] + arguments, result: result)
    return try #require(PlainTextRegistry.renderer(for: command)).render(context)
}

private let oidA = "1a2b3c4d5e6f708192a3b4c5d6e7f8091a2b3c4d"
private let oidB = "5d6e7f8091a2b3c4d5e6f708192a3b4c5d6e7f80"

@Suite("plain text: everyday write commands")
struct BatchBPlainTextTests {

    @Test("open: Opened or Focused and the path")
    func open() throws {
        #expect(try text("open", [], #"{"path":"/r/repo","window":"opened"}"#) == "Opened /r/repo")
        #expect(try text("open", [], #"{"path":"/r/repo","window":"focused"}"#) == "Focused /r/repo")
    }

    @Test("stage, unstage, discard: the echoed paths or hunks on one line; empty reads Nothing")
    func selection() throws {
        #expect(try text("stage", ["a.txt", "b.txt"], #"{"paths":["a.txt","b.txt"]}"#)
            == "staged: a.txt, b.txt")
        #expect(try text("stage", ["--hunk", "h1"], #"{"hunks":["h1","h2"]}"#) == "staged hunks: h1, h2")
        #expect(try text("stage", [], #"{"paths":[]}"#) == "Nothing staged")
        #expect(try text("unstage", ["a.txt"], #"{"paths":["a.txt"]}"#) == "unstaged: a.txt")
        #expect(try text("unstage", [], #"{"hunks":[]}"#) == "Nothing unstaged")
        #expect(try text("discard", ["a.txt"], #"{"paths":["a.txt","dir/b"]}"#) == "discarded: a.txt, dir/b")
        #expect(try text("discard", [], #"{"paths":[]}"#) == "Nothing discarded")
    }

    @Test("commit: [short-oid] subject from --message; amend says so and names the entry")
    func commit() throws {
        #expect(try text("commit", ["--message", "Add parser\n\nBody"], #"{"oid":"\#(oidA)","amended":false}"#)
            == "[1a2b3c4] Add parser")
        #expect(try text("commit", ["--amend"], #"{"oid":"\#(oidB)","amended":true,"entryID":"e42"}"#)
            == "[5d6e7f8] (amended HEAD)\njournal entry: e42")
    }

    @Test("undo and redo: one block per step; an empty walk reads Nothing to")
    func undoRedo() throws {
        let undo = #"""
            {"steps":[{"entry":"e2","operation":"commit","restored":["head","index"],"notRestored":["stash:gone"],
              "detachedFrom":"main","leftAlone":["feature"]},
             {"entry":"e1","operation":"stage","restored":["index"],"notRestored":[],"leftAlone":[]}]}
            """#
        #expect(try text("undo", ["--steps", "2"], undo) == """
            Undid: commit
              restored: head, index
              not restored: stash:gone
              HEAD detached: main is checked out in another worktree
              left alone: feature
            Undid: stage
              restored: index
            """)
        #expect(try text("redo", [], #"{"steps":[{"entry":"e2","restored":["head"],"notRestored":[],"leftAlone":[]}]}"#)
            == "Redid: entry e2\n  restored: head")
        #expect(try text("undo", [], #"{"steps":[]}"#) == "Nothing to undo")
        #expect(try text("redo", [], #"{"steps":[]}"#) == "Nothing to redo")
    }

    @Test("switch: git's messages for a branch, a tracking branch and a detached HEAD")
    func switchBranch() throws {
        #expect(try text("switch", ["feature"], #"{"head":"\#(oidA)","branch":"feature","operation":"switch"}"#)
            == "Switched to branch 'feature'")
        #expect(try text("switch", ["--track", "origin/x"], #"{"head":"\#(oidA)","branch":"x","operation":"switch-track"}"#)
            == "Switched to a new branch 'x', tracking its remote branch")
        #expect(try text("switch", ["--detach", "HEAD~1"], #"{"head":"\#(oidA)","operation":"switch-detach"}"#)
            == "HEAD is now at 1a2b3c4")
    }

    @Test("branch: one line per subcommand")
    func branch() throws {
        #expect(try text("branch", ["create", "feature"], #"{"ref":"refs/heads/feature","oid":"\#(oidA)"}"#)
            == "Created branch feature at 1a2b3c4")
        #expect(try text("branch", ["rename", "old", "new"],
                         #"{"ref":"refs/heads/new","oid":"\#(oidA)","headFollowed":true}"#)
            == "Renamed branch old to new (HEAD follows)")
        #expect(try text("branch", ["rename", "old", "new"],
                         #"{"ref":"refs/heads/new","oid":"\#(oidA)","headFollowed":false}"#)
            == "Renamed branch old to new")
        #expect(try text("branch", ["delete", "feature"], #"{"ref":"refs/heads/feature","oid":"\#(oidA)"}"#)
            == "Deleted branch feature (was 1a2b3c4)")
        #expect(try text("branch", ["upstream", "feature", "origin/feature"],
                         #"{"ref":"refs/heads/feature","oid":"\#(oidA)","upstream":"refs/remotes/origin/feature"}"#)
            == "Branch 'feature' set up to track 'origin/feature'")
    }

    @Test("tag: created lightweight or annotated, and deleted")
    func tag() throws {
        #expect(try text("tag", ["v1", "HEAD"], #"{"ref":"refs/tags/v1","oid":"\#(oidA)","annotated":false}"#)
            == "Created tag v1 at 1a2b3c4")
        #expect(try text("tag", ["v1", "HEAD", "--message", "m"], #"{"ref":"refs/tags/v1","oid":"\#(oidB)","annotated":true}"#)
            == "Created annotated tag v1 (tag object 5d6e7f8)")
        #expect(try text("tag", ["--delete", "v1"], #"{"ref":"refs/tags/v1","oid":"\#(oidA)","annotated":false}"#)
            == "Deleted tag 'v1' (was 1a2b3c4)")
    }

    @Test("stash: list, push, apply, pop with conflicts, drop; an empty list reads No stashes")
    func stash() throws {
        let item0 = #"{"name":"stash@{0}","index":0,"oid":"\#(oidA)","baseOID":"\#(oidB)","includesUntracked":false,"date":1,"message":"WIP on main: fix"}"#
        let item1 = #"{"name":"stash@{1}","index":1,"oid":"\#(oidB)","baseOID":"\#(oidB)","includesUntracked":true,"date":1,"message":"On main: spike"}"#
        #expect(try text("stash", ["list"], #"{"stashes":[\#(item0),\#(item1)]}"#)
            == "stash@{0}: WIP on main: fix\nstash@{1}: On main: spike")
        #expect(try text("stash", ["list"], #"{"stashes":[]}"#) == "No stashes")
        #expect(try text("stash", ["push"], item0) == "Saved stash@{0}: WIP on main: fix")
        #expect(try text("stash", ["apply", "0"], #"{"oid":"\#(oidA)","outcome":"applied"}"#) == "Applied stash 1a2b3c4")
        #expect(try text("stash", ["pop", "0"], #"{"oid":"\#(oidA)","outcome":"conflicted","conflictedPaths":["a.txt","b.txt"]}"#)
            == "Popped stash 1a2b3c4 with conflicts (the stash is kept):\n  a.txt\n  b.txt")
        #expect(try text("stash", ["drop", "0"], #"{"dropped":"\#(oidA)"}"#) == "Dropped stash 1a2b3c4")
    }

    @Test("remote: list as git remote -v, aligned; each edit as one line with its branches")
    func remote() throws {
        let list = #"""
            {"remotes":[{"name":"origin","fetchURL":"git@h:a/b.git","pushURLs":["git@h:a/b.git"]},
                        {"name":"up","pushURLs":[]}]}
            """#
        #expect(try text("remote", ["list"], list) == """
            origin  git@h:a/b.git (fetch)
            origin  git@h:a/b.git (push)
            up      (no URL) (fetch)
            """)
        #expect(try text("remote", ["list"], #"{"remotes":[]}"#) == "No remotes")
        let edit = #"{"remote":{"name":"origin","fetchURL":"https://h/r","pushURLs":["https://h/r"]},"undoable":false}"#
        #expect(try text("remote", ["add", "origin", "https://h/r"], edit) == "Added remote origin: https://h/r")
        #expect(try text("remote", ["set-url", "origin", "https://h/r"], edit) == "Set URL of origin: https://h/r")
        #expect(try text("remote", ["rename", "o", "n"],
                         #"{"name":"n","previousName":"o","trackingBranches":["n/main"],"upstreamOf":["main"],"undoable":false}"#)
            == "Renamed remote o to n\n  tracking branches: n/main\n  upstream of: main")
        #expect(try text("remote", ["remove", "o"], #"{"removed":"o","trackingBranches":[],"upstreamOf":[],"undoable":false}"#)
            == "Removed remote o")
        #expect(try text("remote", ["prune", "origin"], #"{"remote":"origin","pruned":["origin/gone"],"undoable":true}"#)
            == "Pruned from origin:\n  origin/gone")
        #expect(try text("remote", ["prune", "origin"], #"{"remote":"origin","pruned":[],"undoable":true}"#)
            == "Nothing to prune on origin")
    }

    @Test("fetch, pull, push: one line each in git's words")
    func sync() throws {
        #expect(try text("fetch", [], #"{"remotes":["origin","upstream"]}"#) == "Fetched origin, upstream")
        #expect(try text("fetch", [], #"{"remotes":[]}"#) == "No remotes to fetch")
        #expect(try text("pull", [], #"{"outcome":"upToDate"}"#) == "Already up to date.")
        #expect(try text("pull", [], #"{"outcome":"fastForwarded","from":"\#(oidA)","to":"\#(oidB)"}"#)
            == "Fast-forward 1a2b3c4..5d6e7f8")
        #expect(try text("push", [], #"{"remote":"origin","remoteRef":"refs/heads/main","setUpstream":false}"#)
            == "Pushed to origin/main")
        #expect(try text("push", [], #"{"remote":"origin","remoteRef":"refs/heads/main","setUpstream":true}"#)
            == "Pushed to origin/main\nUpstream set to origin/main")
    }

    @Test("an end-to-end envelope renders through PlainTextOutput; --json passes through unchanged")
    func envelope() {
        let stdout = #"{"ok":true,"result":{"outcome":"upToDate"},"schemaVersion":1}"# + "\n"
        #expect(PlainTextOutput.render(stdout: stdout, stderr: "", arguments: ["pull"]).stdout
            == "Already up to date.\n")
        #expect(PlainTextOutput.wantsJSON(["pull", "--json"]))
    }
}
