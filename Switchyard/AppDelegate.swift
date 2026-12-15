// AppDelegate.swift

import AppKit
import YardKit
import YardUI

/// AppKit delegate for the app.
///
/// SwiftUI's `App` protocol has no launch-time hook that fires exactly once
/// before any window is shown, which is what XPC registration needs.
/// `NSApplicationDelegateAdaptor` in `SwitchyardApp` wires this in.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let server = AppXPCServer()
    let agentRegistrar = AgentRegistrar()

    /// #0216: feeds the transport pane's model from `agentRegistrar` (and,
    /// once a source exists, from `server`'s connection accounting).
    let transportBridge: TransportStatusBridge

    override init() {
        transportBridge = TransportStatusBridge(registrar: agentRegistrar)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Register the launch agent before handing the endpoint to the
        // broker — launchd cannot own the Mach service name until the agent
        // is registered.
        agentRegistrar.registerIfNeeded()
        // The registration above may have moved the status; the pane reads
        // what is in the model, so write it through.
        transportBridge.refresh()

        server.repairHandler = { [weak self] in
            self?.agentRegistrar.repair()
        }

        // #0354: the pane's ping source is the app target's XPC machinery.
        // The bridge writes the round-trip's outcome into the model, which
        // is the pane's only source for a reachability claim.
        transportBridge.ping = { [weak self] in
            guard let self else { return }
            self.server.pingBroker { [weak self] reachable, detail in
                self?.transportBridge.setPingOutcome(reachable: reachable, detail: detail)
            }
        }

        server.start()
        server.registerWithBroker()
        transportBridge.ping?()
    }

    // #0084: everything the OS delivers — document drops on the Dock icon
    // and `switchyard://` URL opens alike — funnels through the same
    // focus-or-open rule as the other entry points. This delegate method is
    // the app's ONLY URL handler: the scene volunteers for no external
    // events (#0078's `.handlesExternalEvents(matching: Set())`), so no
    // extra window can open for one, and there is no `.onOpenURL` anywhere
    // to volunteer one.
    func application(_ application: NSApplication, open urls: [URL]) {
        RepositoryOpener.openDelivered(urls: urls)
    }

    /// #0058: a graceful quit ends every watch session deliberately —
    /// `endAll(.appShutdown)` resolves each serving body so its
    /// `sessionEnded` push and reply race the process teardown, instead of
    /// leaving every watching CLI to discover the quit through connection
    /// death. Either path lands exit 5 (`session_terminated`); this one is
    /// the prompt version, and #0349's teardown path 3 owns the ungraceful
    /// one.
    func applicationWillTerminate(_ notification: Notification) {
        server.watchSessionStore.endAll(reason: .appShutdown)
    }

    /// #0793: save the repositories on screen at the first step of a
    /// graceful quit (⌘Q, Sparkle's install-and-relaunch), before any window
    /// closes -- a closing window marks itself off screen.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if OpenRepositories.isEnabled(arguments: ProcessInfo.processInfo.arguments) {
            try? OpenRepositories.save(
                OpenRepositories.snapshot(store: .shared, tabs: .shared),
                to: OpenRepositories.fileURL)
        }
        return .terminateNow
    }
}
