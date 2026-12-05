// PerformReplyDeadlineTests.swift — a slow reply is a result, not exit 2 (#0702)

import Foundation
import Testing

@testable import YardKit

// MARK: - In-process fake

/// An app whose `perform` replies late or never, exported over
/// `NSXPCListener.anonymous()` so the real `AppConnection.call` path runs
/// without the app or the broker. Every other requirement replies at once;
/// none is exercised here.
private final class SlowPerformAppService: NSObject, AppServiceProtocol {
    enum Behaviour: Sendable {
        /// Reply with `body` and exit 0 after `delay`.
        case replyAfter(Duration)
        /// Never call the reply block. It is held, not dropped, so the
        /// request stays open until the client gives up.
        case never
    }

    static let body = Data(#"{"ok":true,"schemaVersion":1}"#.utf8)

    let behaviour: Behaviour
    private let lock = NSLock()
    private var heldReplies: [@Sendable (Data, Int32) -> Void] = []

    init(behaviour: Behaviour) {
        self.behaviour = behaviour
    }

    func appPing(reply: @escaping @Sendable (String) -> Void) {
        reply("pong")
    }

    func perform(
        arguments: [String],
        workingDirectory: String,
        reply: @escaping @Sendable (Data, Int32) -> Void
    ) {
        switch behaviour {
        case .replyAfter(let delay):
            Task {
                try? await Task.sleep(for: delay)
                reply(Self.body, 0)
            }
        case .never:
            lock.withLock { heldReplies.append(reply) }
        }
    }

    func performReferenceTransactionHook(
        state: String,
        environment: [String: String],
        standardInput: Data,
        workingDirectory: String,
        reply: @escaping @Sendable (Int32) -> Void
    ) {
        reply(0)
    }

    func performReview(
        request: Data, workingDirectory: String, reply: @escaping @Sendable (Data) -> Void
    ) {
        reply(Data())
    }

    func performAsk(
        request: Data, workingDirectory: String, reply: @escaping @Sendable (Data) -> Void
    ) {
        reply(Data())
    }

    func performResolve(
        request: Data, workingDirectory: String, reply: @escaping @Sendable (Data) -> Void
    ) {
        reply(Data())
    }

    func performWatch(
        request: Data, client: any WatchClientProtocol, reply: @escaping @Sendable (Data) -> Void
    ) {
        reply(Data())
    }
}

private final class SlowAppListenerDelegate: NSObject, NSXPCListenerDelegate {
    let service: SlowPerformAppService

    init(behaviour: SlowPerformAppService.Behaviour) {
        service = SlowPerformAppService(behaviour: behaviour)
    }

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

/// Owns the listener and its weakly-held delegate for the length of a test.
private struct SlowAppListener {
    let listener: NSXPCListener
    let delegate: SlowAppListenerDelegate

    init(behaviour: SlowPerformAppService.Behaviour) {
        let listener = NSXPCListener.anonymous()
        let delegate = SlowAppListenerDelegate(behaviour: behaviour)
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

// MARK: - Tests

@Suite("perform's reply deadline (#0702)")
struct PerformReplyDeadlineTests {

    /// The bug, end to end through `dispatch`: the app replies six seconds
    /// after the request, one past the old fixed five-second deadline. With
    /// the production default `performTimeout` the CLI prints the app's own
    /// reply and exit code. No elapsed time is asserted — the reply can only
    /// arrive late, never early, and a late reply must still be a result.
    @Test func aReplyArrivingAfterTheOldFiveSecondDeadlineIsTheResult() async throws {
        let fake = SlowAppListener(behaviour: .replyAfter(.seconds(6)))
        defer { fake.listener.invalidate() }

        let result = await dispatch(
            arguments: ["whereami"],
            workingDirectory: "/",
            connect: { fake.connect() },
            environment: [:])

        #expect(result.exitCode == .success)
        #expect(result.stdout == String(decoding: SlowPerformAppService.body, as: UTF8.self))
        #expect(result.stderr.isEmpty)
    }

    /// A deadline that does expire is exit 10 `timed_out` with a message
    /// saying the work may still be running — not exit 2
    /// `broker_unreachable`, which tells an agent the request never landed.
    /// The deadline is injected small so the test does not wait out the
    /// production ceiling; nothing here measures how long it took.
    @Test func anExpiredReplyDeadlineIsTimedOutNotBrokerUnreachable() async throws {
        let fake = SlowAppListener(behaviour: .never)
        defer { fake.listener.invalidate() }

        let result = await dispatch(
            arguments: ["whereami"],
            workingDirectory: "/",
            connect: { fake.connect() },
            environment: [:],
            performTimeout: .milliseconds(200))

        #expect(result.exitCode == .timedOut)
        #expect(result.stderr.hasPrefix("[error] timed_out: "))
        #expect(result.stderr.contains("may still be running"))

        let object = try #require(
            try JSONSerialization.jsonObject(with: Data(result.stdout.utf8)) as? [String: Any])
        #expect(object["ok"] as? Bool == false)
        let error = try #require(object["error"] as? [String: Any])
        #expect(error["code"] as? String == "timed_out")
        #expect((error["message"] as? String)?.contains("may still be running") == true)
    }

    /// The expiry is reported as `.replyTimedOut`, deterministically: the
    /// timeout path finishes the continuation before it invalidates the
    /// connection, so the error handler that invalidation fires cannot win
    /// the race and turn an expired deadline into `.appTerminated` (exit 5).
    /// Repeated because a race lost one time in N is still a bug.
    @Test func performsExpiryIsReplyTimedOutNeverAppTerminated() async throws {
        let fake = SlowAppListener(behaviour: .never)
        defer { fake.listener.invalidate() }

        for _ in 0..<5 {
            let app = fake.connect()
            defer { app.close() }
            do {
                _ = try await app.perform(
                    arguments: ["whereami"], workingDirectory: "/", timeout: .milliseconds(50))
                Issue.record("expected AppConnectionError.replyTimedOut")
            } catch let error as AppConnectionError {
                guard case .replyTimedOut = error else {
                    Issue.record("expected .replyTimedOut, got \(error)")
                    continue
                }
                #expect(error.exitCode == .timedOut)
            }
        }
    }

    @Test func replyTimedOutRowMapsToExitCodeTen() {
        let error = AppConnectionError.replyTimedOut(.seconds(1800))
        #expect(error.exitCode == .timedOut)
        #expect(error.exitCode.rawValue == 10)
        #expect(String(describing: error).contains("may still be running"))
    }

    /// The ceiling is a guard against a wedged app, not a budget for a slow
    /// one: at least ten minutes, so `fetch` on a slow link or `undo` with a
    /// long journal on a large repository is never cut off.
    @Test func performsProductionCeilingIsGenerous() {
        #expect(AppConnection.performReplyCeiling >= .seconds(600))
    }

    /// The connect phase keeps its codes: a broker that cannot be reached is
    /// still exit 2, and a broker lookup that times out (`CLIError.timedOut`,
    /// thrown by `BrokerConnection`) is still exit 2 — only `perform`'s own
    /// expiry moved to 10.
    @Test func connectPhaseFailuresKeepExitCodeTwo() async throws {
        let unreachable = await dispatch(arguments: ["whereami"], workingDirectory: "/") {
            throw CLIError.brokerUnreachable(URLError(.badURL))
        }
        #expect(unreachable.exitCode == .brokerUnreachable)

        let lookupTimedOut = await dispatch(arguments: ["whereami"], workingDirectory: "/") {
            throw CLIError.timedOut(.seconds(5))
        }
        #expect(lookupTimedOut.exitCode == .brokerUnreachable)
    }
}
