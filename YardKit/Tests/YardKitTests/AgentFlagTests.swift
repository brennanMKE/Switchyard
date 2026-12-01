// AgentFlagTests.swift — the global --agent flag and where its name comes from (#0646)

import Foundation
import Testing
@testable import YardKit

@Suite("AgentFlag: --agent, SWITCHYARD_AGENT, CLAUDECODE")
struct AgentFlagTests {

    private func extracted(_ arguments: [String]) -> (name: String?, rest: [String])? {
        try? AgentFlag.extract(arguments).get()
    }

    @Test func extractRemovesTheFlagAndItsValueWhereverItIs() {
        #expect(extracted(["stage", "--agent", "claude-code", "a.txt"])?.name == "claude-code")
        #expect(extracted(["stage", "--agent", "claude-code", "a.txt"])?.rest == ["stage", "a.txt"])
        #expect(extracted(["--agent", "bot", "stage", "a.txt"])?.rest == ["stage", "a.txt"])
        #expect(extracted(["stage", "a.txt", "--agent", "bot"])?.rest == ["stage", "a.txt"])
        #expect(extracted(["stage", "a.txt"])?.name == nil)
        #expect(extracted(["stage", "a.txt"])?.rest == ["stage", "a.txt"])
    }

    @Test func extractLeavesAValueOfAnotherFlagAndEverythingAfterDoubleDash() {
        let message = extracted(["commit", "--message", "--agent"])
        #expect(message?.name == nil)
        #expect(message?.rest == ["commit", "--message", "--agent"])
        let path = extracted(["stage", "--", "--agent", "x"])
        #expect(path?.name == nil)
        #expect(path?.rest == ["stage", "--", "--agent", "x"])
    }

    @Test func extractRefusesAMissingValueABadNameAndARepeat() {
        #expect(throws: AgentFlag.Refusal.missingValue) { try AgentFlag.extract(["stage", "--agent"]).get() }
        #expect(throws: AgentFlag.Refusal.invalidName("two words")) {
            try AgentFlag.extract(["stage", "--agent", "two words"]).get()
        }
        #expect(throws: AgentFlag.Refusal.repeated) {
            try AgentFlag.extract(["stage", "--agent", "a", "--agent", "b"]).get()
        }
    }

    @Test func extractLeavesHookArgvAlone() {
        let hook = ["hook", "reference-transaction", "--agent"]
        #expect(extracted(hook)?.rest == hook)
    }

    @Test func nameFromEnvironmentPrefersSwitchyardAgentThenClaudeCode() {
        #expect(AgentFlag.name(fromEnvironment: ["SWITCHYARD_AGENT": "codex", "CLAUDECODE": "1"]) == "codex")
        #expect(AgentFlag.name(fromEnvironment: ["CLAUDECODE": "1"]) == "claude-code")
        #expect(AgentFlag.name(fromEnvironment: ["SWITCHYARD_AGENT": "bad name", "CLAUDECODE": "1"]) == "claude-code")
        #expect(AgentFlag.name(fromEnvironment: ["CLAUDECODE": "0"]) == nil)
        #expect(AgentFlag.name(fromEnvironment: [:]) == nil)
    }

    @Test func forwardingPutsTheFlagRightAfterTheCommandName() {
        #expect(AgentFlag.forwarding(["stage", "--", "a.txt"], name: "claude-code")
                == ["stage", "--agent", "claude-code", "--", "a.txt"])
        #expect(AgentFlag.forwarding(["stage", "a.txt"], name: nil) == ["stage", "a.txt"])
    }

    // MARK: - dispatch forwards it to the app

    @Test func dispatchForwardsTheEnvironmentsAgentToTheApp() async throws {
        let fake = CapturingAppListener()
        defer { fake.listener.invalidate() }

        _ = await dispatch(arguments: ["stage", "a.txt"], workingDirectory: "/",
                           connect: { fake.connect() }, environment: ["CLAUDECODE": "1"])

        #expect(fake.delegate.service.arguments == ["stage", "--agent", "claude-code", "a.txt"])
    }

    @Test func dispatchForwardsAnExplicitAgentOverTheEnvironment() async throws {
        let fake = CapturingAppListener()
        defer { fake.listener.invalidate() }

        _ = await dispatch(arguments: ["stage", "a.txt", "--agent", "bot"], workingDirectory: "/",
                           connect: { fake.connect() }, environment: ["CLAUDECODE": "1"])

        #expect(fake.delegate.service.arguments == ["stage", "--agent", "bot", "a.txt"])
    }

    @Test func dispatchSendsNoAgentWhenThereIsNone() async throws {
        let fake = CapturingAppListener()
        defer { fake.listener.invalidate() }

        _ = await dispatch(arguments: ["stage", "a.txt"], workingDirectory: "/",
                           connect: { fake.connect() }, environment: [:])

        #expect(fake.delegate.service.arguments == ["stage", "a.txt"])
    }

    @Test func dispatchRefusesAMissingAgentValueWithoutConnecting() async throws {
        let result = await dispatch(arguments: ["stage", "--agent"], workingDirectory: "/",
                                    connect: { throw AppConnectionError.appUnavailable },
                                    environment: [:])

        #expect(result.exitCode == .usage)
        #expect(result.stdout.contains("--agent takes a name"))
    }
}

// MARK: - A fake app that records the argv `perform` receives

private final class CapturingAppService: NSObject, AppServiceProtocol {
    private let lock = NSLock()
    private var _arguments: [String]?

    var arguments: [String]? { lock.withLock { _arguments } }

    func appPing(reply: @escaping @Sendable (String) -> Void) { reply("pong") }

    func perform(
        arguments: [String],
        workingDirectory: String,
        reply: @escaping @Sendable (Data, Int32) -> Void
    ) {
        lock.withLock { _arguments = arguments }
        reply(Data(#"{"schemaVersion":1,"ok":true}"#.utf8), 0)
    }

    func performReferenceTransactionHook(
        state: String, environment: [String: String], standardInput: Data,
        workingDirectory: String, reply: @escaping @Sendable (Int32) -> Void
    ) { reply(0) }

    func performReview(
        request: Data, workingDirectory: String, reply: @escaping @Sendable (Data) -> Void
    ) { reply(Data()) }

    func performAsk(
        request: Data, workingDirectory: String, reply: @escaping @Sendable (Data) -> Void
    ) { reply(Data()) }

    func performResolve(
        request: Data, workingDirectory: String, reply: @escaping @Sendable (Data) -> Void
    ) { reply(Data()) }

    func performWatch(
        request: Data, client: any WatchClientProtocol, reply: @escaping @Sendable (Data) -> Void
    ) { reply(Data()) }
}

private final class CapturingListenerDelegate: NSObject, NSXPCListenerDelegate {
    let service = CapturingAppService()

    func listener(
        _ listener: NSXPCListener,
        shouldAcceptNewConnection connection: NSXPCConnection
    ) -> Bool {
        connection.exportedInterface = XPCInterfaces.appService
        connection.exportedObject = service
        connection.resume()
        return true
    }
}

private struct CapturingAppListener {
    let listener: NSXPCListener
    let delegate: CapturingListenerDelegate

    init() {
        let listener = NSXPCListener.anonymous()
        let delegate = CapturingListenerDelegate()
        listener.delegate = delegate
        listener.resume()
        self.listener = listener
        self.delegate = delegate
    }

    func connect() -> AppConnection {
        let connection = NSXPCConnection(listenerEndpoint: listener.endpoint)
        connection.remoteObjectInterface = XPCInterfaces.appService
        connection.resume()
        return AppConnection(connection: connection)
    }
}

@Test func aNameMustStartWithALetterOrDigit() {
    #expect(AgentFlag.isValidName("claude-code"))
    #expect(AgentFlag.isValidName("9lives"))
    #expect(!AgentFlag.isValidName("--"))
    #expect(!AgentFlag.isValidName("-x"))
    #expect(!AgentFlag.isValidName(".hidden"))
}
