import Foundation
import Testing
import YardGit
@testable import YardUI

@Test("#0793: persistence is on for an ordinary launch and off for UI tests unless asked for")
func openRepositoriesIsEnabled() {
    #expect(OpenRepositories.isEnabled(arguments: ["/Applications/Switchyard.app/Contents/MacOS/Switchyard"]))
    #expect(!OpenRepositories.isEnabled(arguments: ["x", "-uiTestRepository", "/r"]))
    #expect(OpenRepositories.isEnabled(arguments: ["x", "-uiTestRealSurfaces", "-uiTestPersistLayout"]))
}

@Test("#0793: a saved snapshot loads back; a missing, corrupt or future file loads as nil")
func openRepositoriesRoundTrip() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let url = dir.appendingPathComponent(OpenRepositories.fileName)
    #expect(OpenRepositories.load(from: url) == nil)
    let snapshot = OpenRepositoriesSnapshot(paths: ["/a", "/b"], activePath: "/b")
    try OpenRepositories.save(snapshot, to: url)
    #expect(OpenRepositories.load(from: url) == snapshot)
    try Data("{not json".utf8).write(to: url)
    #expect(OpenRepositories.load(from: url) == nil)
    try Data(#"{"schemaVersion":2,"paths":["/a"]}"#.utf8).write(to: url)
    #expect(OpenRepositories.load(from: url) == nil)
}

@Test("#0793: launch order drops repositories that are gone and opens the active one last")
func openRepositoriesLaunchOrder() {
    let snapshot = OpenRepositoriesSnapshot(paths: ["/a", "/gone", "/b", "/c"], activePath: "/a")
    #expect(OpenRepositories.launchOrder(snapshot, exists: { $0 != "/gone" }) == ["/b", "/c", "/a"])
    #expect(OpenRepositories.launchOrder(
        OpenRepositoriesSnapshot(paths: ["/a"], activePath: "/gone"), exists: { $0 != "/gone" }) == ["/a"])
}

@Test("#0793: the snapshot holds on-screen windows' repositories in order, and the active one")
@MainActor
func openRepositoriesSnapshotOnScreenOnly() {
    let tabs = RepositoryTabs(resolver: { path in
        WorktreeContext(topLevel: path, gitDir: path + "/.git", commonDir: path + "/.git", worktreeName: nil)
    })
    let store = WindowStore()
    func tabID(_ path: String) -> UUID? {
        switch tabs.open(path: path) {
        case .opened(let tab), .focusedExisting(let tab, _): return tab.id
        default: return nil
        }
    }
    let first = store.windows[0]
    first.tabIDs = [tabID("/r/one")].compactMap { $0 }
    let second = store.addWindow()
    second.tabIDs = [tabID("/r/two")].compactMap { $0 }
    let closed = store.addWindow()
    closed.tabIDs = [tabID("/r/closed")].compactMap { $0 }
    store.noteShown(first.id)
    store.noteShown(second.id)
    store.noteShown(closed.id)
    store.noteHidden(closed.id)
    store.activeWindowID = second.id
    let snapshot = OpenRepositories.snapshot(store: store, tabs: tabs)
    #expect(snapshot.paths == ["/r/one", "/r/two"])
    #expect(snapshot.activePath == "/r/two")
}
