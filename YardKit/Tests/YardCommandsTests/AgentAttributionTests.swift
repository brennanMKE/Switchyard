// AgentAttributionTests.swift — a CLI invocation's agent reaches the journal (#0646)

import Foundation
import Testing
import YardGit
import YardKit
@testable import YardCommands

@Suite("--agent is recorded in the journal entry")
struct AgentAttributionTests {

    private func newestAgent(in path: String) throws -> JournalEntryMetadata.Agent? {
        let ctx = try WorktreeContext.resolve(path: path)
        return try JournalList.list(in: ctx).items.last?.metadata?.agent
    }

    @Test func stageWithAgentRecordsItAndTheTailParsesWithoutIt() throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        try write("d\n", to: "d.txt", in: repo)

        let reply = try runArm(["stage", "--agent", "claude-code", "d.txt"], in: repo.url.path)

        #expect(reply.exitCode == .success, "\(reply.stdout)")
        #expect(try newestAgent(in: repo.url.path) == .init(name: "claude-code", session: nil))
    }

    @Test func stageWithoutAgentRecordsNone() throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        try write("d\n", to: "d.txt", in: repo)

        _ = try runArm(["stage", "d.txt"], in: repo.url.path)

        #expect(try newestAgent(in: repo.url.path) == nil)
    }

    /// The app's XPC handler calls `runEngineCommand` on a plain dispatch
    /// thread, not inside a task — the binding must hold there too.
    @Test func theAgentIsRecordedWhenCalledOffAnyTask() throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        try write("d\n", to: "d.txt", in: repo)
        let path = repo.url.path
        let done = DispatchSemaphore(value: 0)
        let thread = Thread {
            _ = runEngineCommand(arguments: ["stage", "--agent", "bot-1", "d.txt"], workingDirectory: path)
            done.signal()
        }
        thread.start()
        done.wait()

        #expect(try newestAgent(in: path)?.name == "bot-1")
    }

    @Test func aMalformedAgentIsAUsageFailureAndWritesNothing() throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        try write("d\n", to: "d.txt", in: repo)
        let ctx = try WorktreeContext.resolve(path: repo.url.path)
        let before = try JournalAnchor.list(in: ctx).count

        for arguments in [["stage", "d.txt", "--agent"], ["stage", "--agent", "two words", "d.txt"],
                          ["stage", "--agent", "a", "--agent", "b", "d.txt"]] {
            let reply = try runArm(arguments, in: repo.url.path)
            #expect(reply.exitCode == .usage, "\(arguments): \(reply.stdout)")
        }
        #expect(try JournalAnchor.list(in: ctx).count == before)
    }

    /// An entry written outside any `--agent` scope records nobody, even
    /// right after one that did: the binding ends with the call.
    @Test func theBindingDoesNotOutliveTheCall() throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        try write("d\n", to: "d.txt", in: repo)
        _ = try runArm(["stage", "--agent", "claude-code", "d.txt"], in: repo.url.path)

        _ = try runArm(["unstage", "d.txt"], in: repo.url.path)

        #expect(try newestAgent(in: repo.url.path) == nil)
    }
}
