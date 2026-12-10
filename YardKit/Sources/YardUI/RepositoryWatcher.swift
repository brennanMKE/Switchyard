// RepositoryWatcher.swift
//
// #0731: an open repository window re-reads when something outside it
// changes the repository -- a CLI command the app serves, or plain `git` in
// a terminal. Before this the only external trigger was #0447's app
// activation, so a window that stayed frontmost while an agent worked never
// changed.
//
// Three pieces, each testable on its own:
//
// - `RefreshCoalescer` turns any number of change signals into refreshes:
//   it waits a settle period after the first signal, then refreshes once
//   with every path seen; a signal during the refresh queues exactly one
//   more. Never two refreshes at once.
// - `RepositoryChangeFilter` decides whether a batch of changed paths is
//   worth a refresh: anything under `$GIT_DIR` / `$GIT_COMMON_DIR` is; a
//   working-tree path is unless `git check-ignore` says every one is
//   ignored (a `swift build` writing `.build/` must not reload the window
//   twice a second).
// - `RepositoryEventStream` is the FSEvents source. FSEvents is a signal
//   only ("something changed, re-read"), per CLAUDE.md: the paths it watches
//   come from `WorktreeContext` (`git rev-parse`), and nothing reads the
//   files it reports -- the refresh asks git.
//
// The app's own refresh must never look like a change (#0734). Plain
// `git status` creates and removes `.git/index.lock` on every call, and
// rewrites `.git/index` on every call while a tracked file's mtime is in the
// future (measured 2026-12-09, git 2.54.0), so each refresh caused the next,
// forever. `GitProcess.environment` sets
// `GIT_OPTIONAL_LOCKS=0`, so `status` never writes; the one remaining writer,
// working-tree `git diff`, writes at most once and then converges. There is
// deliberately no suppression here: FSEvents reports `.git/` for an external
// `git add` exactly as for the app's own index write, so a guard would drop
// the changes this file exists to show. `RepositoryWatcherTests` pins it.

import CoreServices
import Foundation
import os
import YardGit
import YardKit

nonisolated private let logger = Logger(subsystem: ServiceNames.logSubsystem, category: "repository-watcher")

// MARK: - Coalescing

/// #0731: turns change signals into refreshes. `run()` is the loop, owned
/// by the window's `.task`; cancelling that task ends it.
///
/// - A signal while idle starts a round: `settle` (the debounce), then
///   `refresh` with every path signalled since the round began.
/// - Signals during `settle` join the round; they do not start another.
/// - A signal during `refresh` starts exactly one more round afterwards.
public final class RefreshCoalescer {
    public typealias Settle = () async throws -> Void
    public typealias Refresh = (_ paths: Set<String>) async -> Void

    private let settle: Settle
    private let refresh: Refresh
    private let wakes: AsyncStream<Void>
    private let continuation: AsyncStream<Void>.Continuation
    private var pending = false
    private var pendingPaths: Set<String> = []

    /// - Parameters:
    ///   - settle: the wait before a round refreshes. Production sleeps;
    ///     tests pass a gate they open by hand. Throwing (a cancelled sleep)
    ///     ends `run()`.
    ///   - refresh: re-reads the repository. An empty set means "no paths
    ///     known" -- a direct nudge -- and must refresh.
    public init(settle: @escaping Settle, refresh: @escaping Refresh) {
        self.settle = settle
        self.refresh = refresh
        (wakes, continuation) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
    }

    isolated deinit {
        continuation.finish()
    }

    /// Something changed. `paths` are what FSEvents reported; a nudge from
    /// the app's own CLI serving passes none.
    public func signal(paths: [String] = []) {
        pending = true
        pendingPaths.formUnion(paths)
        continuation.yield()
    }

    /// The loop. Returns when the calling task is cancelled.
    public func run() async {
        for await _ in wakes {
            // A wake buffered during `settle` belongs to a round that has
            // already refreshed: nothing is pending, so skip it.
            guard pending else { continue }
            do {
                try await settle()
            } catch {
                return
            }
            let paths = pendingPaths
            pending = false
            pendingPaths = []
            await refresh(paths)
        }
    }
}

// MARK: - What to watch and what matters

/// #0731: which changed paths are worth a refresh.
public nonisolated enum RepositoryChangeFilter {

    /// The roots FSEvents watches: the working tree, `$GIT_DIR` and
    /// `$GIT_COMMON_DIR`, each from `git rev-parse` (`WorktreeContext`),
    /// with any root inside another dropped -- a plain repository's `.git`
    /// sits inside its working tree and needs no stream of its own.
    public static func watchRoots(for context: WorktreeContext) -> [String] {
        var roots: [String] = []
        for candidate in [context.topLevel, context.gitDir, context.commonDir].compactMap({ $0 }) {
            let root = trimmed(candidate)
            if roots.contains(where: { contains(root: $0, path: root) }) { continue }
            roots.removeAll { contains(root: root, path: $0) }
            roots.append(root)
        }
        return roots
    }

    /// What a batch of changed paths asks for.
    public enum Decision: Equatable, Sendable {
        /// Refresh without asking git.
        case refresh
        /// Refresh unless every one of these working-tree paths (relative
        /// to the top level) is ignored.
        case askGit([String])
    }

    /// Pure: sorts the batch. An empty batch is a nudge and refreshes; a
    /// path under a git directory, the working tree's root itself, or
    /// anything outside the working tree refreshes; the rest go to
    /// `git check-ignore`.
    public static func decide(paths: Set<String>, context: WorktreeContext) -> Decision {
        guard !paths.isEmpty, let topLevel = context.topLevel.map(trimmed) else { return .refresh }
        let gitDirs = [context.gitDir, context.commonDir].map(trimmed)
        var relative: [String] = []
        for path in paths.map(trimmed).sorted() {
            if gitDirs.contains(where: { contains(root: $0, path: path) }) { return .refresh }
            guard path != topLevel, contains(root: topLevel, path: path) else { return .refresh }
            relative.append(String(path.dropFirst(topLevel.count + 1)))
        }
        return .askGit(relative)
    }

    /// Whether the batch needs a refresh: `decide`, then one
    /// `git check-ignore -z --stdin` for the working-tree paths. Exit 0
    /// lists the ignored ones; exit 1 means none is ignored; anything else
    /// (git failed) refreshes, because a missed refresh is the bug.
    public static func needsRefresh(
        paths: Set<String>, context: WorktreeContext, git: GitProcess = GitProcess()
    ) async -> Bool {
        guard case let .askGit(relative) = decide(paths: paths, context: context),
              let topLevel = context.topLevel
        else { return true }
        let input = Data(relative.map { $0 + "\0" }.joined().utf8)
        guard let output = try? await git.capture(
            ["check-ignore", "-z", "--stdin"], workingDirectory: topLevel, standardInput: input)
        else { return true }
        switch output.exitCode {
        case 1:
            return true
        case 0:
            let ignored = Set(output.standardOutput.split(separator: 0).map { String(decoding: $0, as: UTF8.self) })
            return relative.contains { !ignored.contains($0) }
        default:
            return true
        }
    }

    /// FSEvents reports directories with a trailing slash; git does not.
    static func trimmed(_ path: String) -> String {
        var path = path
        while path.count > 1, path.hasSuffix("/") { path.removeLast() }
        return path
    }

    static func contains(root: String, path: String) -> Bool {
        path == root || path.hasPrefix(root + "/")
    }
}

// MARK: - FSEvents

/// #0731: an FSEvents stream over a repository's watch roots, delivering
/// each batch of changed paths to `handler` on a private queue. Released
/// (stopped and invalidated) on deinit, so the window's task owns its life.
public nonisolated final class RepositoryEventStream: @unchecked Sendable {
    // @unchecked: every stored property is set once in init; the stream is
    // touched only in init and deinit.

    private final class Box: Sendable {
        let handler: @Sendable ([String]) -> Void
        init(handler: @escaping @Sendable ([String]) -> Void) { self.handler = handler }
    }

    private let box: Box
    private let stream: FSEventStreamRef
    private let queue = DispatchQueue(label: "repository-events")

    /// `nil` when FSEvents refuses the paths; the window then refreshes on
    /// activation and on CLI nudges only.
    public init?(paths: [String], latency: TimeInterval = 0.2,
                 handler: @escaping @Sendable ([String]) -> Void) {
        box = Box(handler: handler)
        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(box).toOpaque(),
            retain: nil, release: nil, copyDescription: nil)
        let flags = FSEventStreamCreateFlags(
            kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagNoDefer
                | kFSEventStreamCreateFlagWatchRoot)
        guard let stream = FSEventStreamCreate(
            kCFAllocatorDefault,
            { _, info, _, eventPaths, _, _ in
                guard let info else { return }
                let box = Unmanaged<Box>.fromOpaque(info).takeUnretainedValue()
                let paths = Unmanaged<CFArray>.fromOpaque(eventPaths).takeUnretainedValue() as? [String] ?? []
                box.handler(paths)
            },
            &context, paths as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            latency, flags)
        else {
            logger.error("FSEventStreamCreate refused \(paths, privacy: .public)")
            return nil
        }
        self.stream = stream
        FSEventStreamSetDispatchQueue(stream, queue)
        guard FSEventStreamStart(stream) else {
            // Every property is set, so deinit runs and releases the stream.
            logger.error("FSEventStreamStart failed for \(paths, privacy: .public)")
            return nil
        }
    }

    deinit {
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}
