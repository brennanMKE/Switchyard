// Dispatch.swift

import Foundation

/// Decides how `arguments` should be answered and, for the one case that
/// needs it, runs the command through the app. `connect` is injectable so
/// the decision is testable without an app, a broker, or a launch agent.
/// `performTimeout` is injectable for the same reason: a test proves that
/// an expired reply deadline is exit 10 `timed_out` (the app may still be
/// running the command), not exit 2 `broker_unreachable`, without waiting
/// out the thirty-minute production ceiling (#0702).
///
/// The decision is `route(_:)` in `CommandLineRunner.swift` — a three-way
/// classification (`.local`, `.remote`, `.unknown`), not a single boolean.
/// The three-way split matters: `connect`'s production implementation
/// launches the app if it is not already running, so only a *known*
/// command (`.remote`) may reach it. Collapsing `.remote` and `.unknown`
/// into one "not local" case — the two-way split this function used before
/// — means a typo (`wehreami`) launches a GUI application to be told
/// "unknown subcommand" it could have been told locally, for free.
/// `.unknown` is answered exactly like `.local`: by calling `runYard`
/// directly, which produces the same usage envelope for a name it does not
/// recognize either, without this function building a second copy of that
/// shape.
///
/// The remote path writes back exactly what the app sent: `AppConnection
/// .perform` already returns `runYard`'s own bytes unmodified (see guide
/// §11 decision 15 and `AppConnectionTests.performRoundTripsBytesExactly`),
/// so nothing here re-encodes them — only `Data` → `String` to match this
/// function's return shape, which is lossless for the UTF-8 JSON every
/// command emits.
public func dispatch(
    arguments: [String],
    workingDirectory: String,
    connect: () async throws -> AppConnection = { try await AppConnection.connect() },
    connectHook: () async throws -> AppConnection = {
        try await AppConnection.connect(launchIfNeeded: false)
    },
    connectReview: () async throws -> AppConnection = {
        try await AppConnection.connect(launchIfNeeded: false)
    },
    connectAsk: () async throws -> AppConnection = {
        try await AppConnection.connect(launchIfNeeded: false)
    },
    connectResolve: () async throws -> AppConnection = {
        try await AppConnection.connect(launchIfNeeded: false)
    },
    connectWatch: (any WatchClientProtocol) async throws -> AppConnection = {
        try await AppConnection.connect(launchIfNeeded: false, exportedClient: $0)
    },
    emitWatch: (@Sendable (String) -> Void)? = WatchArm.standardOutputSink,
    environment: [String: String] = ProcessInfo.processInfo.environment,
    performTimeout: Duration = AppConnection.performReplyCeiling
) async -> (stdout: String, stderr: String, exitCode: ExitCode) {
    // #0646: `--agent <name>` is global, so it comes out before `route`
    // reads the command name; the environment fills it in when absent.
    let extracted: (name: String?, rest: [String])
    switch AgentFlag.extract(removingGlobalJSONFlag(arguments)) {
    case let .failure(refusal):
        return connectionFailureResult(exitCode: .usage, message: refusal.message)
    case let .success(value):
        extracted = value
    }
    // #0741: `switchyard <dir>` is `switchyard open <dir>` when <dir> is an
    // existing directory and no command of that name exists.
    let arguments = OpenArm.shorthand(extracted.rest, workingDirectory: workingDirectory)
    let agentName = extracted.name ?? AgentFlag.name(fromEnvironment: environment)
    switch route(arguments) {
    case .local, .unknown:
        // The hook arm (#0154) is local but not pure — it drains stdin and
        // reaches the app over XPC — so dispatch intercepts it before the
        // synchronous `runYard`. Its connector is a second injectable with
        // `launchIfNeeded: false` baked in: a hook must never launch the
        // app, which the ordinary remote `connect` above would do. (`route`
        // can only classify `hook` as `.local`, never `.unknown` — it is in
        // `localCommandNames` — so the name check below is exact.)
        if arguments.first == HookArm.commandName {
            return await HookArm.run(
                arguments: arguments,
                workingDirectory: workingDirectory,
                connect: connectHook)
        }
        return runYard(arguments: arguments)

    case .remote:
        // The review arm (#0055) is remote but not a `perform` round-trip:
        // it opens a request that stays open while the human decides, which
        // the argv-in/envelope-out shape cannot carry. Its connector is a
        // third injectable with `launchIfNeeded: false` baked in — review
        // never launches the app; the app being down is exit 3 (the M4 exit
        // criterion). If this interception were ever dropped, a review argv
        // would reach the app as an ordinary `perform` request and come back
        // "Unknown subcommand" at exit 1 — visible, not silent.
        // #0741: open checks the path is a repository before it connects
        // (a plain folder never launches the app), and activates the app
        // after the window is shown.
        if arguments.first == OpenArm.commandName {
            return await OpenArm.run(
                arguments: arguments,
                workingDirectory: workingDirectory,
                connect: connect,
                performTimeout: performTimeout)
        }
        if arguments.first == ReviewArm.commandName {
            return await ReviewArm.run(
                arguments: arguments,
                workingDirectory: workingDirectory,
                connect: connectReview)
        }
        // The ask arm (#0056) shares review's shape — a request that stays
        // open while the human decides — and gets the same treatment: its
        // own `launchIfNeeded: false` connector (ask never launches the
        // app; the app being down is exit 3). If this interception were
        // ever dropped, an ask argv would reach the app as an ordinary
        // `perform` request and come back "Unknown subcommand" at exit 1.
        if arguments.first == AskArm.commandName {
            return await AskArm.run(
                arguments: arguments,
                workingDirectory: workingDirectory,
                connect: connectAsk)
        }
        // The resolve arm (#0057) shares review's and ask's shape — a
        // request that stays open while the human works — and gets the same
        // treatment: its own `launchIfNeeded: false` connector (resolve
        // never launches the app; the app being down is exit 3). If this
        // interception were ever dropped, a resolve argv would reach the app
        // as an ordinary `perform` request and come back "Unknown
        // subcommand" at exit 1.
        if arguments.first == ResolveArm.commandName {
            return await ResolveArm.run(
                arguments: arguments,
                workingDirectory: workingDirectory,
                connect: connectResolve)
        }
        // The watch arm (#0058) shares their shape AND reverses direction
        // mid-call: it exports a client the app pushes events to for as
        // long as the session is open. Its connector therefore RECEIVES the
        // exported client (production sets it on the connection before
        // resume) and is a fourth injectable with `launchIfNeeded: false`
        // baked in — watch never launches the app; the app being down is
        // exit 3. `emitWatch` makes each event line hit stdout the moment
        // it arrives, the stream contract. If this interception were ever
        // dropped, a watch argv would reach the app as an ordinary
        // `perform` request and come back "Unknown subcommand" at exit 1.
        if arguments.first == WatchArm.commandName {
            return await WatchArm.run(
                arguments: arguments,
                workingDirectory: workingDirectory,
                connect: connectWatch,
                emit: emitWatch)
        }
        do {
            let app = try await connect()
            defer { app.close() }
            let (data, exitCode) = try await app.perform(
                arguments: AgentFlag.forwarding(arguments, name: agentName),
                workingDirectory: workingDirectory,
                timeout: performTimeout)
            return (stdout: String(decoding: data, as: UTF8.self), stderr: "", exitCode: ExitCode(fromAppReply: exitCode))
        } catch let error as AppConnectionError {
            return connectionFailureResult(exitCode: error.exitCode, message: String(describing: error))
        } catch let error as CLIError {
            return connectionFailureResult(
                exitCode: error.exitCode, message: String(describing: error), hint: error.hint)
        } catch {
            return connectionFailureResult(exitCode: .requestFailed, message: String(describing: error))
        }
    }
}

/// Builds the same structured failure envelope `runYard`'s own error paths
/// emit — schemaVersion 1, `ok: false`, `error.code`/`error.message` — from
/// an `ExitCode` the app-connection layer already computed. `AppConnection
/// Error.exitCode` and `CLIError.exitCode` are switched exhaustively over
/// codes 2-5 (#0048), so this only has to turn that code back into the
/// matching `EnvelopeErrorCode` string; `ExitCode.codeLabel` and
/// `EnvelopeErrorCode.rawValue` are the same closed set of strings by
/// construction (`SchemaGoldenTests` pins that both surfaces agree), so the
/// round-trip through `rawValue` cannot land on the wrong code.
private func connectionFailureResult(
    exitCode: ExitCode, message: String, hint: String? = nil
) -> (stdout: String, stderr: String, exitCode: ExitCode) {
    let code = EnvelopeErrorCode(rawValue: exitCode.codeLabel) ?? .requestFailed
    let env = EnvelopeFail(code: code, message: message, hint: hint)
    var human = "[error] \(env.error.code.rawValue): \(env.error.message)\n"
    if let hint {
        human += "[hint] \(hint)\n"
    }
    return (stdout: jsonString(env), stderr: human, exitCode: exitCode)
}
