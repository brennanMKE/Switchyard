// RepositoryWatcherTests.swift
//
// #0731: an open window refreshes when the repository changes outside it.
// The coalescer is driven with a hand-opened settle gate instead of a clock,
// so nothing here sleeps or measures time; the filter is pure except for one
// real `git check-ignore` against a fixture.

import Foundation
import Testing
import YardGit
@testable import YardUI

/// The test's side of a coalescer: a settle gate opened by hand and a
/// record of every refresh. All on the main actor, like the coalescer, so
/// `Task.yield()` is enough to let the loop run: the waits below spin a
/// bounded number of yields -- no sleep, no clock -- and report whether the
/// state arrived, so a broken trigger fails instead of hanging.
@MainActor
private final class Probe {
    var settles = 0
    var refreshes: [Set<String>] = []
    private var gate: CheckedContinuation<Void, Never>?

    func settle() async {
        settles += 1
        await withCheckedContinuation { gate = $0 }
    }

    func refresh(_ paths: Set<String>) {
        refreshes.append(paths)
    }

    var isSettling: Bool { gate != nil }

    func openGate() {
        let gate = gate
        self.gate = nil
        gate?.resume()
    }

    /// Yields until `condition` holds, at most `limit` times.
    func until(_ limit: Int = 10_000, _ condition: () -> Bool) async -> Bool {
        for _ in 0..<limit {
            if condition() { return true }
            await Task.yield()
        }
        return condition()
    }
}

@MainActor
private func makeCoalescer(_ probe: Probe) -> RefreshCoalescer {
    RefreshCoalescer(settle: { await probe.settle() }, refresh: { probe.refresh($0) })
}

@MainActor
@Test("A signal refreshes once the settle period ends, with its paths")
func signalRefreshesAfterSettle() async {
    let probe = Probe()
    let coalescer = makeCoalescer(probe)
    let loop = Task { await coalescer.run() }
    coalescer.signal(paths: ["/r/a.txt"])
    #expect(await probe.until { probe.isSettling })
    #expect(probe.refreshes.isEmpty, "refreshed before the settle period ended")
    probe.openGate()
    #expect(await probe.until { probe.refreshes.count >= 1 })
    #expect(probe.refreshes == [["/r/a.txt"]])
    loop.cancel()
}

@MainActor
@Test("A burst of signals, including during the settle period, is one refresh")
func burstIsOneRefresh() async {
    let probe = Probe()
    let coalescer = makeCoalescer(probe)
    let loop = Task { await coalescer.run() }
    coalescer.signal(paths: ["/r/a"])
    coalescer.signal(paths: ["/r/b"])
    #expect(await probe.until { probe.isSettling })
    coalescer.signal(paths: ["/r/.git/index"])
    probe.openGate()
    #expect(await probe.until { probe.refreshes.count >= 1 })
    #expect(probe.refreshes == [["/r/a", "/r/b", "/r/.git/index"]])
    // The burst's leftover wake must not start a second round: the next
    // round is the one this signal starts, and it is only the second settle.
    coalescer.signal(paths: ["/r/c"])
    #expect(await probe.until { probe.isSettling })
    #expect(probe.settles == 2)
    probe.openGate()
    #expect(await probe.until { probe.refreshes.count >= 2 })
    #expect(probe.refreshes.last == ["/r/c"])
    loop.cancel()
}

@MainActor
@Test("A nudge with no paths refreshes, with an empty path set")
func nudgeRefreshes() async {
    let probe = Probe()
    let coalescer = makeCoalescer(probe)
    let loop = Task { await coalescer.run() }
    coalescer.signal()
    #expect(await probe.until { probe.isSettling })
    probe.openGate()
    #expect(await probe.until { probe.refreshes.count >= 1 })
    #expect(probe.refreshes == [[]])
    loop.cancel()
}

@MainActor
@Test("Cancelling the owning task ends the loop")
func cancellationEndsTheLoop() async {
    let coalescer = RefreshCoalescer(settle: { try await Task.sleep(for: .seconds(3600)) }, refresh: { _ in })
    let loop = Task { await coalescer.run() }
    coalescer.signal()
    loop.cancel()
    await loop.value
}

// MARK: - The filter

private let plain = WorktreeContext(
    topLevel: "/r", gitDir: "/r/.git", commonDir: "/r/.git", worktreeName: nil)
private let linked = WorktreeContext(
    topLevel: "/wt", gitDir: "/r/.git/worktrees/wt", commonDir: "/r/.git", worktreeName: "wt")

@Test("A plain repository watches its working tree alone; a linked worktree adds the common dir")
func watchRoots() {
    #expect(RepositoryChangeFilter.watchRoots(for: plain) == ["/r"])
    #expect(RepositoryChangeFilter.watchRoots(for: linked) == ["/wt", "/r/.git"])
    let bare = WorktreeContext(topLevel: nil, gitDir: "/b.git", commonDir: "/b.git", worktreeName: nil)
    #expect(RepositoryChangeFilter.watchRoots(for: bare) == ["/b.git"])
}

@Test("Git-directory paths, the root and a nudge refresh; working-tree paths ask git")
func decide() {
    #expect(RepositoryChangeFilter.decide(paths: [], context: plain) == .refresh)
    #expect(RepositoryChangeFilter.decide(paths: ["/r/.git/refs/heads/"], context: plain) == .refresh)
    #expect(RepositoryChangeFilter.decide(paths: ["/r/"], context: plain) == .refresh)
    #expect(RepositoryChangeFilter.decide(paths: ["/r/.git"], context: plain) == .refresh)
    #expect(RepositoryChangeFilter.decide(paths: ["/r/.build/debug/", "/r/src/"], context: plain)
        == .askGit([".build/debug", "src"]))
    // A linked worktree's index lives under the common dir.
    #expect(RepositoryChangeFilter.decide(paths: ["/r/.git/worktrees/wt"], context: linked) == .refresh)
    // `/rx` is not inside `/r`.
    #expect(RepositoryChangeFilter.decide(paths: ["/rx/file"], context: plain) == .refresh)
}

@Test("Only ignored working-tree paths need no refresh; any other path does")
func needsRefreshAsksGit() async throws {
    var fixture = try FixtureRepository()
    defer { fixture.destroy() }
    try fixture.build([.init("ignore", files: [".gitignore": ".build/\n"])])
    let context = try await WorktreeContext.resolve(path: fixture.url.path)
    let top = try #require(context.topLevel)
    // FSEvents reports directories that exist; a directory-only pattern
    // (`.build/`) matches only a path git can see is a directory.
    try FileManager.default.createDirectory(
        atPath: "\(top)/.build/debug", withIntermediateDirectories: true)
    #expect(await !RepositoryChangeFilter.needsRefresh(
        paths: ["\(top)/.build/debug/", "\(top)/.build"], context: context))
    #expect(await RepositoryChangeFilter.needsRefresh(
        paths: ["\(top)/.build/debug/", "\(top)/src/"], context: context))
    #expect(await RepositoryChangeFilter.needsRefresh(paths: ["\(top)/.git/"], context: context))
}

// MARK: - The CLI nudge

@MainActor
@Test("A served command nudges the tab whose repository contains its directory, and only that tab")
func noteExternalChangeNudgesTheMatchingTab() throws {
    let contexts = [
        "/r": plain,
        "/other": WorktreeContext(topLevel: "/other", gitDir: "/other/.git", commonDir: "/other/.git", worktreeName: nil),
    ]
    struct Unknown: Error {}
    let tabs = RepositoryTabs(resolver: { path in
        guard let context = contexts[path] else { throw Unknown() }
        return context
    })
    tabs.open(path: "/r")
    tabs.open(path: "/other")
    let r = try #require(tabs.tabs.first { $0.context.topLevel == "/r" })
    let other = try #require(tabs.tabs.first { $0.context.topLevel == "/other" })
    tabs.noteExternalChange(atPath: "/r/sub/dir")
    #expect(r.externalChangeCount == 1)
    #expect(other.externalChangeCount == 0)
    tabs.noteExternalChange(atPath: "/r")
    #expect(r.externalChangeCount == 2)
    tabs.noteExternalChange(atPath: "/nowhere")
    #expect(r.externalChangeCount == 2 && other.externalChangeCount == 0)
}

@Test("Read-only commands do not nudge; writing and unknown ones do")
func servedCommandMayWrite() {
    #expect(!RepositoryTabs.servedCommandMayWrite(["status", "--json"]))
    #expect(!RepositoryTabs.servedCommandMayWrite(["--json", "log"]))
    #expect(!RepositoryTabs.servedCommandMayWrite([]))
    #expect(RepositoryTabs.servedCommandMayWrite(["stage", "HELLO.txt"]))
    #expect(RepositoryTabs.servedCommandMayWrite(["--json", "commit", "--message", "m"]))
    #expect(RepositoryTabs.servedCommandMayWrite(["some-future-command"]))
}

// MARK: - FSEvents

@Test("The event stream reports a file written in a watched repository")
func eventStreamReportsAWrite() async throws {
    var fixture = try FixtureRepository()
    defer { fixture.destroy() }
    try fixture.build([.init("base")])
    let top = fixture.url.path
    let (batches, continuation) = AsyncStream.makeStream(of: [String].self)
    let stream = try #require(RepositoryEventStream(paths: [top], latency: 0.05) { continuation.yield($0) })
    // The first batch naming the working tree, or nil if none arrives
    // within a generous bound (a deadline, not a measurement: CLAUDE.md).
    let seen = await withTaskGroup(of: Bool.self) { group in
        group.addTask {
            for await batch in batches where batch.contains(where: { $0.hasPrefix(top) }) { return true }
            return false
        }
        group.addTask {
            try? await Task.sleep(for: .seconds(60))
            return false
        }
        group.addTask {
            var n = 0
            while !Task.isCancelled {
                n += 1
                try? "hello \(n)\n".write(toFile: "\(top)/HELLO.txt", atomically: false, encoding: .utf8)
                try? await Task.sleep(for: .milliseconds(500))
            }
            return false
        }
        let first = await group.next() ?? false
        group.cancelAll()
        continuation.finish()
        return first
    }
    withExtendedLifetime(stream) {}
    #expect(seen, "no FSEvents batch named the repository after a write")
}

// MARK: - The app's own reads are not changes (#0734)

/// What a write to the git directory would change: the index's inode (git
/// replaces it by renaming `index.lock`), size and mtime, and the git
/// directory's own mtime (any lock file created or renamed in it). Paths
/// come from `git rev-parse`; nothing reads the files' contents.
private struct GitDirStamp: Equatable {
    let indexInode: Int?
    let indexSize: Int?
    let indexModified: Date?
    let gitDirModified: Date?

    init(context: WorktreeContext) throws {
        let index = try FileManager.default.attributesOfItem(atPath: try context.path(for: "index"))
        let gitDir = try FileManager.default.attributesOfItem(atPath: context.gitDir)
        indexInode = (index[.systemFileNumber] as? NSNumber)?.intValue
        indexSize = (index[.size] as? NSNumber)?.intValue
        indexModified = index[.modificationDate] as? Date
        gitDirModified = gitDir[.modificationDate] as? Date
    }
}

@Test("A window refresh writes nothing under the git directory, even with a future-dated tracked file")
func refreshDoesNotWriteTheGitDirectory() async throws {
    var fixture = try FixtureRepository()
    defer { fixture.destroy() }
    try fixture.build([.init("base", files: ["a.txt": "a\n"])])
    // A tracked file dated an hour ahead stays "racily clean" for plain
    // `git status`, which then rewrites the index on every call (measured
    // 2026-12-09) -- the #0734 loop.
    try FileManager.default.setAttributes(
        [.modificationDate: Date().addingTimeInterval(3600)],
        ofItemAtPath: fixture.url.appendingPathComponent("a.txt").path)
    let context = try await WorktreeContext.resolve(path: fixture.url.path)

    // The first refresh may write once: working-tree `git diff` records the
    // new stat data whatever GIT_OPTIONAL_LOCKS says, then converges.
    _ = try await loadRepositoryWindow(at: fixture.url.path)
    let before = try GitDirStamp(context: context)
    _ = try await loadRepositoryWindow(at: fixture.url.path)
    _ = try await loadRepositoryWindow(at: fixture.url.path)
    let after = try GitDirStamp(context: context)
    #expect(after == before, "a refresh wrote under $GIT_DIR, so the watcher would refresh again")
}
