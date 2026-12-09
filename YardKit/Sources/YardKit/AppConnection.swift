// AppConnection.swift
//
// Ported from ../../RemoteControl/BridgeKit/Sources/remotectl/AppConnection.swift
// (MIT, same author — see CLAUDE.md and issue #0048's planning update).
// Copyright the original author; substantial portions retained here under
// the same MIT terms as this project.
//
// Scoped to the client side only: connecting, polling, and mapping failures
// to exit codes. The app accepting a connection and exporting a real service
// interface is #0215 — this file is proven against an in-process
// NSXPCListener.anonymous(), not against the running app.

import AppKit
import Foundation

/// A direct connection to the running app.
///
/// Getting one takes three steps, and the middle one is the whole point of the
/// broker: ask the broker for the app's anonymous listener endpoint, then open
/// `NSXPCConnection(listenerEndpoint:)` against it. The endpoint is a live mach
/// right, so it can only arrive over an existing XPC connection — there is no
/// file or defaults key it could have been left in.
///
/// `@unchecked Sendable` for the same reason as ``BrokerConnection``: it wraps an
/// `NSXPCConnection`, which is not `Sendable` but is safe across queues.
public final class AppConnection: @unchecked Sendable {
    private let connection: NSXPCConnection

    /// Not `private`: the seam a test uses to construct an `AppConnection`
    /// directly from an in-process `NSXPCConnection(listenerEndpoint:)`
    /// against `NSXPCListener.anonymous()`, exercising the real `call` path
    /// without the app or the broker.
    init(connection: NSXPCConnection) {
        self.connection = connection
    }

    /// Connects to the app, launching it first if it isn't registered yet.
    ///
    /// - Parameters:
    ///   - launchIfNeeded: `--no-launch` passes `false` here. When the broker
    ///     has no endpoint registered and this is `false`, this throws
    ///     ``AppConnectionError/appUnavailable`` instead of launching the app.
    ///   - requireApp: `--require-app` passes `true` here. When the broker has
    ///     no endpoint registered, this fails fast with
    ///     ``AppConnectionError/appUnavailable`` before attempting a launch,
    ///     regardless of `launchIfNeeded`.
    ///   - exportedClient: the watch arm's CLI-exported client (#0058). When
    ///     non-nil it is set as this connection's `exportedObject` — with
    ///     `XPCInterfaces.watchClient` as the interface, BEFORE `resume()`,
    ///     like everything else on a fresh connection — so the app can push
    ///     events to it while the watch session is open. Nil (the default)
    ///     exports nothing, exactly as every pre-watch caller expects.
    public static func connect(
        launchIfNeeded: Bool = true,
        requireApp: Bool = false,
        launchTimeout: Duration = .seconds(10),
        exportedClient: (any WatchClientProtocol)? = nil
    ) async throws -> AppConnection {
        // #0729: `SWITCHYARD_BROKER_SERVICE_NAME` points the CLI at another
        // Mach service and never launches the app — the app registers only
        // the real name, so launching it cannot satisfy an override. The
        // binary tests set it to a name that cannot exist, so a command that
        // reaches this path exits 2 instead of reaching (or launching) the
        // Switchyard.app on the machine running `swift test`.
        let override = ProcessInfo.processInfo.environment[ServiceNames.brokerServiceOverrideVariable]
            .flatMap { $0.isEmpty ? nil : $0 }
        let serviceName = override ?? ServiceNames.machServiceName
        return try await connect(
            broker: BrokerConnection(machServiceName: serviceName),
            reconnectBroker: { BrokerConnection(machServiceName: serviceName) },
            launchIfNeeded: launchIfNeeded && override == nil,
            requireApp: requireApp,
            launchTimeout: launchTimeout,
            exportedClient: exportedClient)
    }

    /// The real body of `connect`, with the broker injectable. Not `public`:
    /// a test hands this an in-process fake broker
    /// (`NSXPCListener.anonymous()` exporting `BrokerProtocol`) to exercise
    /// `launchIfNeeded`/`requireApp` without launchd or the app — see
    /// `AppConnectionTests`.
    ///
    /// - Parameters:
    ///   - reconnectBroker: makes a FRESH broker connection for each attempt
    ///     after the first one failed with ``CLIError/brokerUnreachable(_:)``.
    ///     An `NSXPCConnection` to a Mach service that was not there is
    ///     invalidated for good, so retrying on `broker` itself can never
    ///     succeed. A test injects a sequence of fakes (#0722).
    ///   - launch: opens the app. A test injects a counter, so the
    ///     launch decision is proven without launching anything (#0722).
    static func connect(
        broker: BrokerConnection,
        reconnectBroker: @escaping @Sendable () -> BrokerConnection = { BrokerConnection() },
        launch: () throws -> Void = { try AppConnection.launchApp() },
        launchIfNeeded: Bool,
        requireApp: Bool,
        launchTimeout: Duration,
        exportedClient: (any WatchClientProtocol)? = nil
    ) async throws -> AppConnection {
        defer { broker.close() }

        // "Broker unreachable" and "no endpoint registered" are different
        // failures. The latter means the broker is fine and the app simply
        // isn't running. The former means launchd has no broker job — and
        // before the app's FIRST launch that is always the case, because the
        // app is what registers the agent with `SMAppService` (#0722). So an
        // unreachable broker launches the app once too, then polls fresh
        // broker connections within the same bound. If the broker is still
        // unreachable at the deadline (the agent awaits approval in Login
        // Items, or registration failed), the final probe rethrows
        // `brokerUnreachable` — exit 2, with `CLIError.hint`.
        var endpoint: NSXPCListenerEndpoint?
        do {
            endpoint = try await broker.appEndpoint()
        } catch CLIError.brokerUnreachable where launchIfNeeded && !requireApp {
            try launch()
            endpoint = try await poll(timeout: launchTimeout) {
                do {
                    return try await probeEndpoint(reconnectBroker)
                } catch CLIError.brokerUnreachable {
                    // The agent is still being registered; keep polling.
                    return nil
                }
            }
            if endpoint == nil {
                // Decides the exit code: still unreachable throws (exit 2);
                // reachable with no endpoint falls through to exit 3 below.
                endpoint = try await probeEndpoint(reconnectBroker)
            }
            guard let endpoint else {
                throw AppConnectionError.appUnavailable
            }
            return open(endpoint, exportedClient: exportedClient)
        }

        if endpoint == nil {
            if requireApp {
                throw AppConnectionError.appUnavailable
            }
            if launchIfNeeded {
                try launchApp()
                endpoint = try await poll(timeout: launchTimeout) {
                    try await broker.appEndpoint()
                }
            }
        }

        guard let endpoint else {
            throw AppConnectionError.appUnavailable
        }
        return open(endpoint, exportedClient: exportedClient)
    }

    /// One `appEndpoint` call on a broker connection made for it, closed
    /// afterwards whatever the outcome.
    private static func probeEndpoint(
        _ makeBroker: () -> BrokerConnection
    ) async throws -> NSXPCListenerEndpoint? {
        let broker = makeBroker()
        defer { broker.close() }
        return try await broker.appEndpoint()
    }

    private static func open(
        _ endpoint: NSXPCListenerEndpoint,
        exportedClient: (any WatchClientProtocol)?
    ) -> AppConnection {
        let connection = NSXPCConnection(listenerEndpoint: endpoint)
        connection.remoteObjectInterface = XPCInterfaces.appService
        if let exportedClient {
            // The watch session's reverse direction (#0058): the app calls
            // BACK on this object for as long as the session is open. Both
            // properties must be set BEFORE resume(), or calls to the
            // exported object silently do nothing — same rule as the
            // app-side export.
            connection.exportedInterface = XPCInterfaces.watchClient
            connection.exportedObject = exportedClient
        }
        connection.resume()
        return AppConnection(connection: connection)
    }

    /// Polls `fetch` until it returns a value or `timeout` elapses.
    ///
    /// Checks before it waits: the first attempt happens immediately, and
    /// `interval` is only paid between attempts, not before the first one.
    /// A nil result immediately after launching the app is normal, not a
    /// failure: app registration races app launch. The bound is what
    /// matters — without it a broken app hangs the CLI forever.
    ///
    /// - Parameter sleep: The wait between attempts, injectable for the same
    ///   reason `clock` is: a test proving "a transient nil eventually
    ///   yields the value" needs the loop to actually iterate, and this
    ///   suite's own contention can delay a real `Task.sleep` by tens of
    ///   seconds regardless of the duration requested (measured, #0048).
    ///   That makes any assertion depending on a real sleep completing
    ///   within a deadline a measurement of the machine, not of `poll` —
    ///   the same defect Rule 7c names for elapsed-time assertions, just
    ///   reached through a dependency instead of a direct `#expect`. A test
    ///   for that property injects a no-op here so the loop's *logic* is
    ///   exercised without paying for a real, delay-prone suspension.
    ///   Production never overrides this.
    public static func poll<Value: Sendable>(
        timeout: Duration,
        interval: Duration = .milliseconds(250),
        clock: ContinuousClock = ContinuousClock(),
        sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        _ fetch: @Sendable () async throws -> Value?
    ) async rethrows -> Value? {
        let deadline = clock.now + timeout

        while clock.now < deadline {
            if let value = try await fetch() {
                return value
            }
            // `rethrows` may only throw from `fetch`, so a cancellation from
            // `sleep` itself is swallowed here rather than propagated — the
            // loop's own bound (`clock.now < deadline`) is what ends it.
            try? await sleep(interval)
        }
        return nil
    }

    static func launchApp() throws {
        guard
            let url = NSWorkspace.shared.urlForApplication(
                withBundleIdentifier: ServiceNames.bundleIdentifier
            )
        else {
            throw AppConnectionError.appNotInstalled
        }

        let configuration = NSWorkspace.OpenConfiguration()
        // The point is to get the app's XPC listener up, not to steal focus.
        configuration.activates = false
        configuration.addsToRecentItems = false

        // openApplication is callback-based; this bridges it and is bounded by
        // the caller's poll deadline anyway.
        NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }

    public func close() {
        connection.invalidate()
    }

    // MARK: - Calls

    public func appPing(timeout: Duration = .seconds(5)) async throws -> String {
        try await call(timeout: timeout) { app, complete in
            app.appPing { complete(.success($0)) }
        }
    }

    /// How long `perform` waits for the app's reply before giving up (#0702).
    ///
    /// The connection is already up when `perform` starts — the broker
    /// lookup and any launch have their own short deadlines in `connect` —
    /// so the only thing this bounds is how long the app takes to RUN the
    /// command. That is measured in seconds on a large repository or a long
    /// journal (`undo` took >5 s with ~100 journal entries; every write on
    /// git/git took >5 s), and a fetch or push over a slow network can take
    /// minutes. Thirty minutes is a ceiling against a wedged app, not an
    /// expectation: RemoteControl's rule is "always use a timeout", and an
    /// agent's own tool timeout will usually fire first.
    public static let performReplyCeiling: Duration = .seconds(30 * 60)

    /// Sends `arguments` and `workingDirectory` to the app and returns
    /// exactly what it sent back: the envelope bytes and the raw exit code
    /// value. Nothing here decodes, re-encodes, or trims the bytes — the
    /// caller (the CLI) writes `stdout` to its own stdout unmodified and
    /// converts `exitCode` with ``ExitCode/init(fromAppReply:)``. See guide
    /// §11 decision 15.
    ///
    /// When `timeout` expires the app may still be running the command, so
    /// this throws ``AppConnectionError/replyTimedOut(_:)`` (exit 10,
    /// `timed_out`) — never `CLIError.timedOut`, whose exit 2 says the broker
    /// was unreachable, which by this point is false (#0702).
    public func perform(
        arguments: [String],
        workingDirectory: String,
        timeout: Duration = AppConnection.performReplyCeiling
    ) async throws -> (stdout: Data, exitCode: Int32) {
        try await call(
            timeout: timeout,
            timeoutError: { AppConnectionError.replyTimedOut($0) }
        ) { app, complete in
            app.perform(arguments: arguments, workingDirectory: workingDirectory) { data, exitCode in
                complete(.success((data, exitCode)))
            }
        }
    }

    /// Sends one hook invocation to the app (#0154): the state argument, the
    /// hook process's environment, and the stdin bytes the CLI already gated
    /// and drained. Returns the app's exit code for the decision — always 0
    /// by #0042's totality invariant, and the hook arm exits 0 even when
    /// this call throws.
    public func performReferenceTransactionHook(
        state: String,
        environment: [String: String],
        standardInput: Data,
        workingDirectory: String,
        timeout: Duration = .seconds(5)
    ) async throws -> Int32 {
        try await call(timeout: timeout) { app, complete in
            app.performReferenceTransactionHook(
                state: state,
                environment: environment,
                standardInput: standardInput,
                workingDirectory: workingDirectory) { exitCode in
                complete(.success(exitCode))
            }
        }
    }

    /// Opens one review request and waits for the app's outcome bytes
    /// (#0055). The caller owns the deadline — the review arm passes
    /// `--timeout` plus its backstop margin — and maps a `CLIError.timedOut`
    /// thrown here to ``ExitCode/timedOut`` rather than this type's default
    /// broker mapping, because "nobody answered the review" is not "the
    /// broker was unreachable".
    public func performReview(
        request: Data,
        workingDirectory: String,
        timeout: Duration = .seconds(5)
    ) async throws -> Data {
        try await call(timeout: timeout) { app, complete in
            app.performReview(request: request, workingDirectory: workingDirectory) { data in
                complete(.success(data))
            }
        }
    }

    /// Opens one ask request and waits for the app's outcome bytes
    /// (#0056). The caller owns the deadline — the ask arm passes
    /// `--timeout` plus its backstop margin — and maps a `CLIError.timedOut`
    /// thrown here to ``ExitCode/timedOut`` rather than this type's default
    /// broker mapping, because "nobody answered the ask" is not "the broker
    /// was unreachable".
    public func performAsk(
        request: Data,
        workingDirectory: String,
        timeout: Duration = .seconds(5)
    ) async throws -> Data {
        try await call(timeout: timeout) { app, complete in
            app.performAsk(request: request, workingDirectory: workingDirectory) { data in
                complete(.success(data))
            }
        }
    }

    /// Opens one resolve request and waits for the app's outcome bytes
    /// (#0057). The caller owns the deadline — the resolve arm passes
    /// `--timeout` plus its backstop margin — and maps a `CLIError.timedOut`
    /// thrown here to ``ExitCode/timedOut`` rather than this type's default
    /// broker mapping, because "nobody answered the resolve" is not "the
    /// broker was unreachable".
    public func performResolve(
        request: Data,
        workingDirectory: String,
        timeout: Duration = .seconds(5)
    ) async throws -> Data {
        try await call(timeout: timeout) { app, complete in
            app.performResolve(request: request, workingDirectory: workingDirectory) { data in
                complete(.success(data))
            }
        }
    }

    /// Opens one watch session and awaits the app's session-end bytes
    /// (#0058) — potentially hours later. Unlike every other call here there
    /// is NO timeout task: the session is long-lived by design, and the watch
    /// arm races its own deadline and signal latch against this await. The
    /// reply block fires once, at session end; the connection's error handler
    /// covers the app quitting mid-session — either resume wins, funnelled
    /// through `ResumeOnce`.
    ///
    /// `client` is the CLI-exported object the app pushes to — the same
    /// instance `connect(exportedClient:)` set on this connection. It travels
    /// as the method's own `client` argument; the app receives it as its
    /// proxy.
    public func performWatch(
        request: Data,
        client: any WatchClientProtocol
    ) async throws -> Data {
        let once = ResumeOnce<Data>()
        return try await withCheckedThrowingContinuation { continuation in
            once.attach(continuation)

            // @Sendable is required: Foundation types this parameter as a
            // plain closure, and without it the closure would inherit the
            // enclosing isolation and trap when XPC calls it off that
            // queue.
            let proxy = self.connection.remoteObjectProxyWithErrorHandler {
                @Sendable error in
                once.finish(.failure(AppConnectionError.appTerminated(error)))
            }
            guard let app = proxy as? any AppServiceProtocol else {
                once.finish(.failure(CLIError.protocolMismatch("AppServiceProtocol")))
                return
            }
            app.performWatch(request: request, client: client) { reasonData in
                once.finish(.success(reasonData))
            }
        }
    }

    /// - Parameter timeoutError: what the call throws when `timeout`
    ///   expires. Defaults to `CLIError.timedOut`, which the review, ask and
    ///   resolve arms catch and map to exit 10 themselves; `perform` passes
    ///   ``AppConnectionError/replyTimedOut(_:)`` so its expiry is honest
    ///   without the caller having to remap it.
    private func call<T: Sendable>(
        timeout: Duration,
        timeoutError: @escaping @Sendable (Duration) -> any Error = { CLIError.timedOut($0) },
        _ invoke: @escaping @Sendable (any AppServiceProtocol, @escaping @Sendable (Result<T, any Error>) -> Void) -> Void
    ) async throws -> T {
        let once = ResumeOnce<T>()

        return try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                try await withCheckedThrowingContinuation { continuation in
                    once.attach(continuation)

                    // @Sendable is required: Foundation types this parameter as a
                    // plain closure, and without it the closure would inherit the
                    // enclosing isolation and trap when XPC calls it off that
                    // queue.
                    let proxy = self.connection.remoteObjectProxyWithErrorHandler {
                        @Sendable error in
                        once.finish(.failure(AppConnectionError.appTerminated(error)))
                    }
                    guard let app = proxy as? any AppServiceProtocol else {
                        once.finish(.failure(CLIError.protocolMismatch("AppServiceProtocol")))
                        return
                    }
                    invoke(app) { once.finish($0) }
                }
            }

            group.addTask {
                try await Task.sleep(for: timeout)
                // Finish the reply's continuation with the timeout error
                // BEFORE invalidating: invalidation fires the error handler
                // above, which would otherwise race this task and could
                // report an expired deadline as `.appTerminated` (exit 5).
                // `ResumeOnce` drops whichever result comes second, so both
                // children now throw the same error and `group.next()`
                // cannot pick the wrong one.
                let error = timeoutError(timeout)
                once.finish(.failure(error))
                self.connection.invalidate()
                throw error
            }

            let value = try await group.next()!
            group.cancelAll()
            return value
        }
    }
}

public enum AppConnectionError: Error, CustomStringConvertible, Sendable {
    case appUnavailable
    case appNotInstalled
    case appTerminated(any Error)
    case undecodableResponse
    /// The app accepted the request but did not reply within `perform`'s
    /// deadline (#0702). Not `broker_unreachable`: the broker answered and
    /// the connection is up — the app is busy, and may still finish.
    case replyTimedOut(Duration)

    public var description: String {
        switch self {
        case .appUnavailable:
            "the broker is reachable but no app endpoint is registered"
        case .appNotInstalled:
            "no application with bundle identifier \(ServiceNames.bundleIdentifier) is registered with LaunchServices"
        case .appTerminated(let underlying):
            "lost the connection to the app: \(underlying.localizedDescription)"
        case .undecodableResponse:
            "the app replied with something that could not be decoded"
        case .replyTimedOut(let duration):
            "the app did not reply within \(duration.seconds)s; the operation may still be running "
                + "in the app — check the repository's state before retrying"
        }
    }

    /// The `ExitCode` this failure maps to. Switched exhaustively — no
    /// `default` — so a new case is a compile error rather than a silently
    /// wrong code.
    public var exitCode: ExitCode {
        switch self {
        case .appUnavailable: .appUnavailable
        case .appNotInstalled: .appUnavailable
        case .appTerminated: .sessionTerminated
        case .undecodableResponse: .requestFailed
        case .replyTimedOut: .timedOut
        }
    }
}
