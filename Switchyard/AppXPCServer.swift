// AppXPCServer.swift
//
// Ported from ../../RemoteControl/RemoteControl/AppXPCServer.swift (MIT,
// same author — see CLAUDE.md and issue #0047's planning update). Copyright
// the original author; substantial portions retained here under the same
// MIT terms as this project.
//
// Scoped to the anonymous listener and broker registration only. Serving
// accepted connections, long-lived sessions, heartbeats, teardown, and
// orphan reaping are #0213 — this file does not implement any of them.

import AppKit
import Foundation
import YardCommands
import YardKit
import YardUI
import os

/// The app's side of the direct CLI connection.
///
/// The app publishes an *anonymous* listener — it cannot publish a named
/// one, which is the entire reason the broker agent exists — and hands the
/// resulting endpoint to the broker. A CLI then asks the broker for that
/// endpoint and connects straight to the app. Nothing after the handoff
/// travels through the broker.
@MainActor
final class AppXPCServer {
    private static let logger = Logger(subsystem: ServiceNames.logSubsystem, category: "xpc")

    /// Anonymous listener. A named `NSXPCListener(machServiceName:)` would
    /// fail here: only launchd can own a service name.
    private let listener = NSXPCListener.anonymous()

    /// Must be held strongly — `NSXPCListener.delegate` is weak, and a
    /// delegate that is only locally owned is deallocated and connections
    /// are silently refused.
    private var listenerDelegate: ListenerDelegate?

    /// The app's connection to the broker, kept open for the process
    /// lifetime so the broker can detect the app going away and drop the
    /// stale endpoint.
    private var brokerConnection: NSXPCConnection?

    /// Claimed the first time the broker connection's error handler observes
    /// an actual failure, so repair runs at most once per launch.
    ///
    /// `nonisolated` and backed by a lock (see `RepairGate`), not an actor:
    /// the error handler closure below is `@Sendable` and fires on XPC's own
    /// queue, not the main actor, so the claim must be checkable synchronously
    /// from there without a hop.
    nonisolated private let repairGate = RepairGate()

    /// Runs the agent repair (unregister + re-register with `SMAppService`).
    /// Set by whoever owns the `AgentRegistrar` — `AppXPCServer` has no
    /// dependency on `ServiceManagement` itself, so it stays testable without
    /// one. Called at most once per launch, driven by `repairGate`.
    var repairHandler: (() -> Void)?

    /// The app's pending reviews (#0055) — one per repository, replaceable,
    /// each armed with its own timeout. Owned by the server so every accepted
    /// CLI connection shares one store (a pending review is not per-connection
    /// state) and round 2's sheet can bind to the same instance.
    private let pendingReviews = PendingReviewStore()

    /// The app's pending asks (#0056) — one FIFO queue per repository, the
    /// head presented and armed with its own timeout. Owned by the server
    /// for the same reason as `pendingReviews`: a pending ask is not
    /// per-connection state, and the sheet binds to the same instance.
    private let pendingAsks = PendingAskStore()

    /// The app's pending resolves (#0057) — one per repository, replaceable
    /// (the review semantics, not ask's queue), each armed with its own
    /// timeout. Owned by the server for the same reason as `pendingReviews`.
    private let pendingResolves = PendingResolveStore()

    /// The app's active watch sessions (#0058) — push-based, no event
    /// history (see `WatchSessionStore`). Owned by the server for the same
    /// reason as the pending stores: a session is not per-connection state.
    private let watchSessions = WatchSessionStore()

    /// #0055 round 2: the review sheet's bridge, over the same store. The
    /// app delegate hands `reviewBridge.center` to `ContentView`; the
    /// delegate threads the bridge into each `AppService` so a review
    /// request's diff reaches the sheet.
    let reviewBridge: ReviewSheetBridge

    /// #0056: the ask sheet's bridge, over the ask store — the same shape
    /// as `reviewBridge`.
    let askBridge: AskSheetBridge

    /// #0057 round 2: the resolve pane's bridge, over the resolve store —
    /// the same shape as `reviewBridge`.
    let resolveBridge: ResolvePaneBridge

    init() {
        reviewBridge = ReviewSheetBridge(store: pendingReviews)
        askBridge = AskSheetBridge(store: pendingAsks)
        resolveBridge = ResolvePaneBridge(store: pendingResolves)
    }

    /// The store behind `reviewBridge` — what `ListenerDelegate` threads
    /// into each `AppService`.
    var pendingReviewStore: PendingReviewStore { pendingReviews }

    /// The store behind `askBridge` — what `ListenerDelegate` threads into
    /// each `AppService`.
    var pendingAskStore: PendingAskStore { pendingAsks }

    /// The store behind the resolve pane (round 2, #0057) — what
    /// `ListenerDelegate` threads into each `AppService`.
    var pendingResolveStore: PendingResolveStore { pendingResolves }

    /// The store behind the watch sessions (#0058) — what
    /// `ListenerDelegate` threads into each `AppService`. The app's quit
    /// path (round 2) calls `endAll(reason: .appShutdown)` on this.
    var watchSessionStore: WatchSessionStore { watchSessions }

    // MARK: - Lifecycle

    /// Resumes the anonymous listener.
    ///
    /// Accepting a connection is declined for now — exporting a real service
    /// interface to accepted CLIs is #0213. The listener still needs to be
    /// live so its `endpoint` is a real, resumed one by the time it is
    /// handed to the broker.
    func start() {
        let delegate = ListenerDelegate(
            pendingReviews: pendingReviews,
            pendingAsks: pendingAsks,
            pendingResolves: pendingResolves,
            reviewBridge: reviewBridge,
            askBridge: askBridge,
            resolveBridge: resolveBridge,
            watchSessions: watchSessions)
        listenerDelegate = delegate
        listener.delegate = delegate
        listener.resume()
        Self.logger.info("anonymous listener resumed")
    }

    // MARK: - Broker registration

    /// Hands the anonymous listener's endpoint to the broker.
    ///
    /// Called at launch and again whenever the broker connection is
    /// interrupted. The broker can be killed and restarted independently of
    /// the app, and an endpoint registered with a dead broker is worth
    /// nothing, so re-registering is not optional.
    func registerWithBroker() {
        // Reuse the existing connection if there is one: after an
        // *interruption* the connection object is still usable, and
        // recreating it needlessly loses the invalidation handler wiring.
        let connection = brokerConnection ?? makeBrokerConnection()

        // `@Sendable` is load-bearing, not decoration. Foundation types this
        // parameter as a plain `(any Error) -> Void`, so a closure written
        // inside this @MainActor method inherits main-actor isolation and
        // Swift emits an isolation assertion at its entry. XPC then calls it
        // on its own queue and the process dies with SIGTRAP in
        // _swift_task_checkIsolatedSwift. Marking the closure @Sendable
        // makes it nonisolated, which is what it must be.
        let proxy = connection.remoteObjectProxyWithErrorHandler { @Sendable [weak self] error in
            let message = error.localizedDescription
            Task { @MainActor in
                Self.logger.error("broker connection error: \(message, privacy: .public)")
            }

            // This is where a *failed call* is actually observed — repair is
            // driven from here, at most once per launch, never from
            // `service.status`. The claim itself must happen synchronously,
            // on whatever queue XPC calls this on, so two overlapping
            // failures cannot both win it.
            guard let self, self.repairGate.claim() else { return }
            Task { @MainActor [weak self] in
                Self.logger.notice("broker call failed — repairing agent registration")
                self?.repairHandler?()
                self?.registerWithBroker()
            }
        }

        guard let broker = proxy as? BrokerProtocol else {
            Self.logger.error("broker proxy does not conform to BrokerProtocol")
            return
        }

        // registerAppEndpoint is a one-way call: no reply block, so it
        // returns immediately whether or not the broker received it, and
        // failures only surface asynchronously through the error handler
        // above. Do not treat a successful return here as proof that
        // registration happened.
        broker.registerAppEndpoint(listener.endpoint)
        Self.logger.info("endpoint handed to broker")
    }

    // MARK: - Broker ping

    /// Probes the broker with a real `brokerPing` round-trip (#0354) and
    /// reports the outcome exactly once — either the reply arrives, or the
    /// connection-level error handler fires. This round-trip is the pane's
    /// only source for any reachability claim: `SMAppService.status` has
    /// been observed reporting `.enabled` while launchd held no service, so
    /// registration belief never gets to say "reachable".
    ///
    /// The completion is delivered on the main actor. A failed ping does
    /// NOT drive repair: repair stays owned by `registerWithBroker()`'s
    /// error handler, which observes the failed calls that actually need
    /// it, at most once per launch through `repairGate`.
    func pingBroker(_ completion: @escaping @MainActor @Sendable (_ reachable: Bool, _ detail: String?) -> Void) {
        let connection = brokerConnection ?? makeBrokerConnection()

        // @Sendable for the same reason as every handler above: these are
        // plain closure types in Foundation, and without it the closure
        // inherits main-actor isolation and traps when XPC calls it on its
        // own queue.
        let proxy = connection.remoteObjectProxyWithErrorHandler { @Sendable error in
            let message = error.localizedDescription
            Task { @MainActor in completion(false, message) }
        }

        guard let broker = proxy as? BrokerProtocol else {
            completion(false, "broker proxy does not conform to BrokerProtocol")
            return
        }

        broker.brokerPing { @Sendable version in
            Task { @MainActor in completion(true, version) }
        }
    }

    // MARK: - The header's conflict hand-off (#0394)

    /// Registers the app-owned pending resolve behind the repository
    /// header's Resolve Conflicts… button (#0394).
    ///
    /// The encoded request carries an empty `commonDir` —
    /// `runResolveRequest` fills the resolved one in before registering,
    /// exactly as it does for the CLI — and every conflicted path's scope
    /// (`pathspec: nil`). The timeout is 86 400 seconds because there is no
    /// CLI backstop to beat: the pane simply never times out in practice.
    /// `owner` stays the default `PendingOwner()` — a fresh token no CLI
    /// connection was ever handed — so no connection's invalidation can
    /// abandon an app-owned request. The `onPending` bridge is
    /// `performResolve`'s exact shape, so the pane gets the same per-path
    /// details the CLI path delivers; the await returns when the human
    /// decides, the request times out, or it is superseded.
    ///
    /// `@Sendable` on the closure is load-bearing, the same rule as every
    /// handler above: written inside this `@MainActor` method it would
    /// otherwise inherit main-actor isolation, and `runResolveRequest`
    /// calls it from its own nonisolated context — an isolation assertion
    /// trap, not a routing bug.
    func beginInAppResolve(repositoryPath: String) async {
        let request = ResolveRequest(commonDir: "", pathspec: nil, timeoutSeconds: 86_400)
        guard let requestData = try? JSONEncoder().encode(request) else { return }
        let store = pendingResolves
        let bridge = resolveBridge
        _ = await runResolveRequest(
            requestData: requestData,
            workingDirectory: repositoryPath,
            store: store,
            onPending: { @Sendable registered, context, details, errorMessage in
                Task { @MainActor in
                    bridge.pendingDidRegister(
                        request: registered,
                        context: context,
                        details: details,
                        errorMessage: errorMessage)
                }
            })
    }

    private func makeBrokerConnection() -> NSXPCConnection {
        let connection = NSXPCConnection(machServiceName: ServiceNames.machServiceName)
        // Set before resume(), or calls silently do nothing.
        connection.remoteObjectInterface = XPCInterfaces.broker

        // Interruption: the broker died but this connection object can be
        // reused. Re-register, because the restarted broker has an empty
        // registry.
        //
        // @Sendable for the same reason as the error handler above — these
        // are plain `() -> Void` in Foundation, and without it they inherit
        // main-actor isolation and trap when XPC calls them off the main
        // queue.
        connection.interruptionHandler = { @Sendable [weak self] in
            Task { @MainActor [weak self] in
                Self.logger.notice("broker connection interrupted, re-registering")
                self?.registerWithBroker()
            }
        }

        // Invalidation: permanently dead. The connection object cannot be
        // reused, so drop it; the next registerWithBroker() builds a fresh
        // one.
        connection.invalidationHandler = { @Sendable [weak self] in
            Task { @MainActor [weak self] in
                Self.logger.notice("broker connection invalidated")
                self?.brokerConnection = nil
            }
        }

        connection.resume()
        brokerConnection = connection
        return connection
    }
}

// MARK: - Listener delegate

/// `nonisolated` because XPC invokes this on its own queues, and the app
/// target compiles with `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`.
private nonisolated final class ListenerDelegate: NSObject, NSXPCListenerDelegate {
    private let pendingReviews: PendingReviewStore
    private let pendingAsks: PendingAskStore
    private let pendingResolves: PendingResolveStore
    private let reviewBridge: ReviewSheetBridge
    private let askBridge: AskSheetBridge
    private let resolveBridge: ResolvePaneBridge
    private let watchSessions: WatchSessionStore

    init(
        pendingReviews: PendingReviewStore,
        pendingAsks: PendingAskStore,
        pendingResolves: PendingResolveStore,
        reviewBridge: ReviewSheetBridge,
        askBridge: AskSheetBridge,
        resolveBridge: ResolvePaneBridge,
        watchSessions: WatchSessionStore
    ) {
        self.pendingReviews = pendingReviews
        self.pendingAsks = pendingAsks
        self.pendingResolves = pendingResolves
        self.reviewBridge = reviewBridge
        self.askBridge = askBridge
        self.resolveBridge = resolveBridge
        self.watchSessions = watchSessions
        super.init()
    }

    func listener(
        _ listener: NSXPCListener,
        shouldAcceptNewConnection connection: NSXPCConnection
    ) -> Bool {
        // #0349: one ownership token per accepted CLI connection. The
        // connection's AppService registers every pending under it, and the
        // invalidation handler below abandons exactly those pendings — a
        // CLI dying never touches another connection's pending.
        let owner = PendingOwner()

        // Both must be set BEFORE resume(), or calls silently do nothing — no
        // error, no reply, no crash. Same rule as the client side.
        connection.exportedInterface = XPCInterfaces.appService
        connection.exportedObject = AppService(
            pendingReviews: pendingReviews,
            pendingAsks: pendingAsks,
            pendingResolves: pendingResolves,
            reviewBridge: reviewBridge,
            askBridge: askBridge,
            resolveBridge: resolveBridge,
            watchSessions: watchSessions,
            owner: owner)

        // #0349: the CLI's connection dying — cleanly exited, killed, or
        // interrupted hard enough to invalidate — is the abandonment
        // signal. The stores mark the connection's pendings orphaned, the
        // sheets banner immediately, the pendings stay decidable, and each
        // pending's own timer remains the reaper (see the stores' reaping
        // policy). Set BEFORE resume(), like everything else on a fresh
        // connection. @Sendable for the same reason as every handler in
        // AppXPCServer: these are plain `() -> Void` in Foundation, and
        // without it the closure inherits main-actor isolation and traps
        // when XPC calls it off the main queue. The stores are captured
        // through local lets — the app-lifetime singletons, `@unchecked
        // Sendable` — so the closure captures only Sendable values.
        let reviewStore = pendingReviews
        let askStore = pendingAsks
        let resolveStore = pendingResolves
        let watchStore = watchSessions
        connection.invalidationHandler = { @Sendable in
            reviewStore.abandonAll(ownedBy: owner)
            askStore.abandonAll(ownedBy: owner)
            resolveStore.abandonAll(ownedBy: owner)
            // A watch session whose CLI died is dropped, not pushed to —
            // the peer is gone (#0058). The store resolves the serving
            // body's await with `.detached` so nothing leaks.
            watchStore.dropAll(ownedBy: owner)
        }

        connection.resume()
        return true
    }
}

// MARK: - Exported service

/// The object exported to an accepted CLI connection.
///
/// One instance per accepted connection: `ListenerDelegate` creates one each
/// time `shouldAcceptNewConnection` fires, the connection retains it as its
/// `exportedObject`, and it is released when that connection invalidates. No
/// session state lives here — that is #0213, deliberately after this.
///
/// `nonisolated` for the same reason as `ListenerDelegate`: XPC reaches this
/// object on its own queues, not the main actor, and the app target compiles
/// with `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`.
private nonisolated final class AppService: NSObject, AppServiceProtocol {
    private static let logger = Logger(
        subsystem: ServiceNames.logSubsystem, category: "app-service")

    /// The server's shared pending-review store, threaded through the
    /// delegate. All accepted connections register into the same store.
    private let pendingReviews: PendingReviewStore

    /// The server's shared pending-ask store (#0056) — same discipline.
    private let pendingAsks: PendingAskStore

    /// The server's shared pending-resolve store (#0057) — same discipline.
    private let pendingResolves: PendingResolveStore

    /// #0055 round 2: delivers a registered request's resolved context and
    /// diff to the review sheets.
    private let reviewBridge: ReviewSheetBridge

    /// #0056: delivers a registered ask's resolved context to the ask
    /// sheets (tab routing only — an ask has no diff).
    private let askBridge: AskSheetBridge

    /// #0057 round 2: delivers a registered resolve's resolved context and
    /// per-path conflict details to the resolve panes.
    private let resolveBridge: ResolvePaneBridge

    /// The server's shared watch-session store (#0058) — same discipline as
    /// the pending stores: all accepted connections register into the same
    /// store, and the push-based session shape lives there.
    private let watchSessions: WatchSessionStore

    /// The ownership token for THIS connection's pendings (#0349): the
    /// listener delegate mints one per accepted connection and shares it
    /// with the connection's invalidation handler, so a connection death
    /// abandons exactly the pendings this service registered.
    private let owner: PendingOwner

    init(
        pendingReviews: PendingReviewStore,
        pendingAsks: PendingAskStore,
        pendingResolves: PendingResolveStore,
        reviewBridge: ReviewSheetBridge,
        askBridge: AskSheetBridge,
        resolveBridge: ResolvePaneBridge,
        watchSessions: WatchSessionStore,
        owner: PendingOwner
    ) {
        self.pendingReviews = pendingReviews
        self.pendingAsks = pendingAsks
        self.pendingResolves = pendingResolves
        self.reviewBridge = reviewBridge
        self.askBridge = askBridge
        self.resolveBridge = resolveBridge
        self.watchSessions = watchSessions
        self.owner = owner
        super.init()
    }

    func appPing(reply: @escaping @Sendable (String) -> Void) {
        // Bundle.main.infoDictionary is safe to read from any queue, so no
        // main-actor hop is needed here.
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        reply(version ?? "unknown")
    }

    /// Forwards to `performCommand`, the single body both sides of the wire
    /// run — kept in `YardKit` so the package test suite exercises the exact
    /// bytes this app sends, rather than a copy that could drift from it.
    ///
    /// #0084: a request names its repository by its working directory, so
    /// the request also opens that repository through the SAME focus-or-open
    /// rule every other entry point uses (`RepositoryTabs.open(path:)`).
    /// #0730 narrowed it: only a successful writing command opens the
    /// repository, after the command, in the background and without
    /// activating the app (`noteServed`). The hop is fire-and-forget: the
    /// CLI's reply must not wait on UI work, and a refusal is logged rather
    /// than shown as a modal the user never asked for.
    func perform(
        arguments: [String],
        workingDirectory: String,
        reply: @escaping @Sendable (Data, Int32) -> Void
    ) {
        // #0730: no window work BEFORE the command any more. The old hop
        // here ran `NSApp.activate()` and `openInWindow` for every command,
        // read-only ones included, and re-presented a repository's window on
        // every call; `noteServed` below does the window work once the
        // command has finished, for writing commands only, without
        // activating the app.
        // #0741: `switchyard open [path]` is window work, not engine work:
        // it opens or focuses the repository's window WITH activation and
        // replies once the window is placed. The CLI activates the app too,
        // through Launch Services, after this reply.
        if arguments.first == "open" {
            Task { @MainActor in
                let result = ServedRepositoryOpen.serve(
                    arguments: arguments, workingDirectory: workingDirectory)
                reply(Data(result.stdout.utf8), Int32(result.exitCode.rawValue))
            }
            return
        }
        // #0057: the engine-backed commands run here first — the composition
        // `EngineCommands.runEngineCommand` documents as the app's (`… ?? `
        // `runYard`), and the one the resolve arm's post-reply conflicts
        // re-check rides (`perform(arguments: ["conflicts"])`).
        if let engine = runEngineCommand(arguments: arguments, workingDirectory: workingDirectory) {
            let exitCode = Int32(engine.exitCode.rawValue)
            reply(Data(engine.stdout.utf8), exitCode)
            Self.noteServed(arguments: arguments, exitCode: exitCode, workingDirectory: workingDirectory)
            return
        }
        let result = performCommand(arguments: arguments, workingDirectory: workingDirectory)
        reply(result.stdout, result.exitCode)
        Self.noteServed(arguments: arguments, exitCode: result.exitCode, workingDirectory: workingDirectory)
    }

    /// #0731: the command has finished, so the window showing its
    /// repository re-reads now rather than whenever FSEvents delivers. The
    /// open hop above ran BEFORE the command (and a focused, already-active
    /// app gets no activation refresh), which is why a frontmost window
    /// stayed stale. Fire-and-forget, after the reply, like that hop.
    ///
    /// #0730: and a repository no window shows gets one, in the background
    /// (`ServedRepositoryWindow.show`): only after a successful writing
    /// command, never re-presenting a window already on screen, never
    /// activating the app.
    private static func noteServed(arguments: [String], exitCode: Int32, workingDirectory: String) {
        guard !workingDirectory.isEmpty, RepositoryTabs.servedCommandMayWrite(arguments) else { return }
        Task { @MainActor in
            RepositoryTabs.shared.noteExternalChange(atPath: workingDirectory)
            let outcome = ServedRepositoryWindow.show(
                forServedCommand: arguments, exitCode: exitCode, workingDirectory: workingDirectory)
            if case .refused = outcome {
                Self.logger.error("XPC open refused for \(workingDirectory, privacy: .public)")
            }
        }
    }

    /// Forwards to `runReferenceTransactionHook` (YardCommands), the single
    /// body the package tests exercise — same pattern as `perform` above.
    /// The hook arm (#0154) connects with `launchIfNeeded: false`, so this
    /// only ever runs for an app that was already up, and the reply is the
    /// decision's exit code — 0 by #0042's totality invariant; the arm
    /// exits 0 regardless.
    ///
    /// The server's watch-session store rides along as the #0058 tap: every
    /// entry the hook records is bridged to the watching CLIs here.
    func performReferenceTransactionHook(
        state: String,
        environment: [String: String],
        standardInput: Data,
        workingDirectory: String,
        reply: @escaping @Sendable (Int32) -> Void
    ) {
        reply(runReferenceTransactionHook(
            state: state,
            environment: environment,
            standardInput: standardInput,
            workingDirectory: workingDirectory,
            watchStore: watchSessions))
    }

    /// Forwards to `runReviewRequest` (YardCommands), the single body the
    /// package tests exercise — same pattern as `perform` above. The reply
    /// may take minutes: the serving body runs on its own task and the reply
    /// block is called when the human decides, the pending review times out,
    /// or it is superseded — long after this method returns.
    func performReview(
        request: Data,
        workingDirectory: String,
        reply: @escaping @Sendable (Data) -> Void
    ) {
        let store = pendingReviews
        let bridge = reviewBridge
        Task {
            let outcomeData = await runReviewRequest(
                requestData: request,
                workingDirectory: workingDirectory,
                store: store,
                onPending: { requestData, context, files, errorMessage in
                    Task { @MainActor in
                        bridge.pendingDidRegister(
                            request: requestData,
                            context: context,
                            files: files,
                            errorMessage: errorMessage)
                    }
                },
                owner: owner)
            reply(outcomeData)
        }
    }

    /// Forwards to `runAskRequest` (YardCommands), the single body the
    /// package tests exercise — same pattern as `performReview` above. The
    /// reply may take minutes: the serving body runs on its own task and
    /// the reply block is called when the human answers the head of the
    /// repository's queue, the head times out — long after this method
    /// returns.
    func performAsk(
        request: Data,
        workingDirectory: String,
        reply: @escaping @Sendable (Data) -> Void
    ) {
        let store = pendingAsks
        let bridge = askBridge
        Task {
            let outcomeData = await runAskRequest(
                requestData: request,
                workingDirectory: workingDirectory,
                store: store,
                onPending: { requestData, context in
                    Task { @MainActor in
                        bridge.pendingDidRegister(request: requestData, context: context)
                    }
                },
                owner: owner)
            reply(outcomeData)
        }
    }

    /// Forwards to `runResolveRequest` (YardCommands), the single body the
    /// package tests exercise — same pattern as `performReview` above. The
    /// reply may take minutes: the serving body runs on its own task and the
    /// reply block is called when the human answers, the request times out,
    /// or it is superseded — long after this method returns.
    ///
    /// `onPending` delivers the resolved context and per-path details to the
    /// resolve pane's bridge (the #0057 round-2 wiring, the way
    /// `reviewBridge` was threaded in for #0055's sheet).
    func performResolve(
        request: Data,
        workingDirectory: String,
        reply: @escaping @Sendable (Data) -> Void
    ) {
        let store = pendingResolves
        let bridge = resolveBridge
        Task {
            let outcomeData = await runResolveRequest(
                requestData: request,
                workingDirectory: workingDirectory,
                store: store,
                onPending: { registered, context, details, errorMessage in
                    Task { @MainActor in
                        bridge.pendingDidRegister(
                            request: registered,
                            context: context,
                            details: details,
                            errorMessage: errorMessage)
                    }
                },
                owner: owner)
            reply(outcomeData)
        }
    }

    /// Forwards to `WatchServing.handle` (YardKit), the single body the
    /// package tests exercise — same pattern as `performAsk` above. The
    /// reply may take hours: the serving body runs on its own task, pushes
    /// every event through the CLI-exported client proxy as the store
    /// broadcasts it, and replies once at session end — long after this
    /// method returns.
    func performWatch(
        request: Data,
        client: any WatchClientProtocol,
        reply: @escaping @Sendable (Data) -> Void
    ) {
        // The client is an XPC remote proxy — safe to call from any queue,
        // but typed as a non-`Sendable` existential, which `@Sendable`
        // closures refuse to capture. `Transferred` confines that fact to
        // the one named type, the way `NSXPCListenerEndpoint` is carried.
        let clientBox = Transferred(client)
        let store = watchSessions
        let owner = self.owner
        Task {
            let reasonData = await WatchServing.handle(
                requestData: request,
                store: store,
                push: { data in clientBox.value.event(data) },
                sessionEnder: { data in clientBox.value.sessionEnded(reason: data) },
                owner: owner)
            reply(reasonData)
        }
    }
}
