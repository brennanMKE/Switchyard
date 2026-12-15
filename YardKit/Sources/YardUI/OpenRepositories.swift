// OpenRepositories.swift
//
// #0793: the repositories open on screen are saved when the app quits (any
// graceful quit, including Sparkle's install-and-relaunch) and opened again
// at the next launch through `RepositoryOpener.open(path:)`, the funnel every
// other open uses. #0083's layout restore was never wired to a save, so
// nothing ever came back.

import Foundation
import YardKit

/// What is saved: the open repositories' paths in window order, and the
/// path of the window that was active.
public nonisolated struct OpenRepositoriesSnapshot: Codable, Equatable, Sendable {
    public static let schemaVersionCurrent = 1
    public var schemaVersion: Int
    public var paths: [String]
    public var activePath: String?

    public init(paths: [String], activePath: String?) {
        schemaVersion = Self.schemaVersionCurrent
        self.paths = paths
        self.activePath = activePath
    }
}

public enum OpenRepositories {
    /// Beside `repositories.json` in the state directory the CLI shares.
    public nonisolated static let fileName = "open-repositories.json"

    public nonisolated static var fileURL: URL {
        ServiceNames.stateDirectory().appendingPathComponent(fileName, isDirectory: false)
    }

    /// On for an ordinary launch. A UI-test launch (any `-uiTest…` argument)
    /// neither restores nor saves, so one test's windows never leak into the
    /// next -- unless it passes `-uiTestPersistLayout` (#0793's spike).
    public nonisolated static func isEnabled(arguments: [String]) -> Bool {
        if arguments.contains("-uiTestPersistLayout") { return true }
        return !arguments.contains { $0.hasPrefix("-uiTest") }
    }

    /// The repositories in windows on screen now, in window order. A window
    /// that was closed is not saved. The path is the working tree's top level
    /// when known, else the path the repository was opened by.
    public static func snapshot(store: WindowStore, tabs: RepositoryTabs) -> OpenRepositoriesSnapshot {
        var paths: [String] = []
        var activePath: String?
        for window in store.windows where store.isOnScreen(window.id) {
            for id in window.tabIDs {
                guard let tab = tabs.tab(for: id) else { continue }
                let path = tab.context.topLevel ?? tab.openPath
                if !paths.contains(path) { paths.append(path) }
                if window.id == store.activeWindowID { activePath = path }
            }
        }
        return OpenRepositoriesSnapshot(paths: paths, activePath: activePath)
    }

    public nonisolated static func save(_ snapshot: OpenRepositoriesSnapshot, to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        try encoder.encode(snapshot).write(to: url, options: .atomic)
    }

    /// Never throws: a missing, corrupt or foreign-schema file is nil, and
    /// the launch is a fresh one.
    public nonisolated static func load(from url: URL) -> OpenRepositoriesSnapshot? {
        guard let data = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(OpenRepositoriesSnapshot.self, from: data),
              snapshot.schemaVersion == OpenRepositoriesSnapshot.schemaVersionCurrent
        else { return nil }
        return snapshot
    }

    /// The order to reopen a snapshot's repositories: every path that still
    /// exists, the active one last so its window ends up in front.
    public nonisolated static func launchOrder(
        _ snapshot: OpenRepositoriesSnapshot,
        exists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
    ) -> [String] {
        var order = snapshot.paths.filter(exists)
        if let active = snapshot.activePath, let index = order.firstIndex(of: active) {
            order.append(order.remove(at: index))
        }
        return order
    }

    /// Paths queued at launch, opened once the first window has appeared.
    private static var pending: [String] = []

    /// The app's `init()` calls this: queue the saved repositories.
    public static func restoreAtLaunch(from url: URL) {
        guard let snapshot = load(from: url) else { return }
        pending = launchOrder(snapshot)
    }

    /// Opens the queued repositories, once. `ContentView.onAppear` calls it
    /// after installing `WindowPresenter.shared.show`, which every open past
    /// the first needs to present its window.
    public static func openPending() {
        let paths = pending
        pending = []
        for path in paths {
            _ = RepositoryOpener.open(path: path)
        }
    }
}
