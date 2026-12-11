// PlainTextRendererTests.swift — the generic renderer, whereami, and the output decision (#0743).

import Foundation
import Testing
@testable import YardKit

private func json(_ text: String) throws -> JSONValue {
    try #require(JSONValue.parse(Data(text.utf8)))
}

@Suite("plain-text rendering")
struct PlainTextRendererTests {

    @Test("generic: scalars as key: value, nested indented, scalar lists dashed, flat objects as a table")
    func generic() throws {
        let value = try json("""
            {"name":"main","count":2,"clean":true,"missing":null,"tags":["v1","v2"],"empty":[],
             "upstream":{"ref":"origin/main","ahead":1},
             "files":[{"path":"a.txt","state":"M"},{"path":"long/b.txt","state":"A"}]}
            """)
        let text = GenericPlainText.render(value, fieldOrder: ["name", "count"])
        #expect(text == """
            name: main
            count: 2
            clean: true
            empty: (none)
            files:
              PATH        STATE
              a.txt       M
              long/b.txt  A
            tags:
              - v1
              - v2
            upstream:
              ahead: 1
              ref: origin/main
            """)
    }

    @Test("generic: an empty payload renders nothing; nested arrays of objects are dashed blocks")
    func genericEdges() throws {
        #expect(GenericPlainText.render(.object([:])) == "")
        let value = try json(#"{"items":[{"oid":"abc","parents":["p1"]}]}"#)
        #expect(GenericPlainText.render(value) == "items:\n  - oid: abc\n    parents:\n      - p1")
    }

    @Test("generic one-line event form")
    func oneLine() throws {
        let value = try json(#"{"path":"a.txt","type":"changed","refs":["x"]}"#)
        #expect(GenericPlainText.oneLine(value) == "type: changed  path: a.txt  refs: [1 items]")
    }

    @Test("whereami: branch, upstream, operations, counts, stashes, HEAD")
    func whereami() throws {
        let value = try json("""
            {"branch":"main","upstream":"origin/main","ahead":2,"behind":1,"isMidRebase":false,
             "isMidMerge":true,"isMidCherryPick":false,"isMidRevert":false,"stashCount":1,
             "untrackedCount":3,"unstagedCount":2,"stagedCount":1,"hasConflicts":false,
             "conflictCount":0,"headOID":"a1b2c3d","rawHead":"a1b2c3d0000"}
            """)
        let text = WhereamiPlainText.render(PlainTextContext(command: "whereami", result: value))
        #expect(text == """
            On branch main
            2 ahead, 1 behind origin/main
            Merge in progress
            1 staged, 2 unstaged, 3 untracked, 0 conflicted
            1 stash
            HEAD a1b2c3d
            """)
    }

    @Test("whereami: detached HEAD, and an unexpected payload falls back to generic")
    func whereamiDetached() throws {
        let detached = try json(#"{"headOID":"a1b2c3d","stagedCount":0}"#)
        let text = try #require(WhereamiPlainText.render(PlainTextContext(command: "whereami", result: detached)))
        #expect(text.hasPrefix("HEAD detached at a1b2c3d\n"))
        #expect(WhereamiPlainText.render(PlainTextContext(command: "whereami", result: .object([:]))) == nil)
    }

    @Test("render: success uses the command's renderer; failure goes to stderr with the hint")
    func renderEnvelope() {
        let ok = #"{"ok":true,"result":{"headOID":"a1b2c3d","branch":"main"},"schemaVersion":1}"#
        let rendered = PlainTextOutput.render(stdout: ok, stderr: "", arguments: ["whereami"])
        #expect(rendered.stdout.hasPrefix("On branch main\n"))
        #expect(rendered.stdout.hasSuffix("\n"))

        let fail = #"{"error":{"code":"usage","hint":"Try this.","message":"Bad."},"ok":false,"schemaVersion":1}"#
        let failed = PlainTextOutput.render(stdout: fail, stderr: "[error] usage: Bad.\n", arguments: ["x"])
        #expect(failed.stdout == "")
        #expect(failed.stderr == "error: Bad.\nhint: Try this.\n")
    }

    @Test("render: help, version and schema pass through untouched")
    func passthrough() {
        let help = "switchyard — help\n"
        #expect(PlainTextOutput.render(stdout: help, stderr: "", arguments: ["--help"]).stdout == help)
        let schema = #"{"ok":true,"result":{"commands":[]},"schemaVersion":1}"#
        #expect(PlainTextOutput.render(stdout: schema, stderr: "", arguments: ["schema"]).stdout == schema)
    }

    @Test("wantsJSON: only a global --json, not a flag's value")
    func wantsJSON() {
        #expect(!PlainTextOutput.wantsJSON(["status"]))
        #expect(PlainTextOutput.wantsJSON(["status", "--json"]))
        #expect(PlainTextOutput.wantsJSON(["--json", "status"]))
        #expect(!PlainTextOutput.wantsJSON(["reword", "abc", "--message", "--json"]))
    }

    @Test("command key: two-word specs, and --agent is skipped")
    func commandKey() {
        #expect(PlainTextOutput.commandKey(["wt", "where"])?.key == "wt where")
        #expect(PlainTextOutput.commandKey(["wt", "list"])?.key == "wt")
        #expect(PlainTextOutput.commandKey(["--agent", "bot", "status", "--json"])?.key == "status")
    }

    @Test("every remote command has exactly one registered renderer")
    func registryCoversEveryCommand() {
        let names = CommandRegistry.all.map(\.name).filter { !["switchyard", "skill"].contains($0) }
        let registered = PlainTextRegistry.renderers.map { $0.command }
        #expect(Set(registered) == Set(names))
        #expect(registered.count == Set(registered).count)
    }
}
