// JournalUndoPreview.swift — what an undo walk would change, read without
// changing anything (#0624, guide §11 decision 50).

import Foundation

/// What undoing back to an entry would do, in the terms the toolbar's
/// "Undo X will…" preview shows: the branches and tags that move, the
/// commits that come back and the ones that leave every branch, what the
/// staging area and the working files look like afterwards, the files a
/// first step would refuse to overwrite (#0622), and the remotes — which
/// an undo never touches.
///
/// **Read-only.** Every value comes from the same snapshots the restore
/// applies (`JournalRestore.refsSnapshot`, the entry's index and worktree
/// slots) diffed against fresh captures of the present. Captures write
/// objects to the object database, as every checkpoint does; no ref, index
/// or file moves, and no journal entry is written.
///
/// **A walk of N steps ends at the Nth entry's snapshot**, so refs, the
/// index and the files are compared against `finalStep`. Only the *first*
/// step can refuse with #0622's later-changes check — after it, the newest
/// entry's outcome is that step's target and nothing has changed since — so
/// `laterChanges` compares against `firstStep`, exactly as
/// `JournalRestore.restoreAssumingLock` step 4b will.
public struct JournalUndoPreview: Sendable, Equatable {

    /// One ref the undo writes to a different value than it holds now.
    public struct RefMove: Sendable, Equatable {
        public enum Direction: Sendable, Equatable {
            /// The new value is an ancestor of the current one.
            case back
            /// The current value is an ancestor of the new one.
            case forward
            /// Neither: the history was rewritten.
            case moved
            /// The ref does not exist now; the undo creates it again.
            case recreated
        }

        /// The full ref name, `refs/heads/main`.
        public let ref: String
        /// The value now, nil when the ref does not exist.
        public let from: String?
        public let to: String
        public let direction: Direction

        public init(ref: String, from: String?, to: String, direction: Direction) {
            self.ref = ref
            self.from = from
            self.to = to
            self.direction = direction
        }
    }

    /// One commit, for the lists of commits that return and leave.
    public struct Commit: Sendable, Equatable {
        public let oid: String
        public let subject: String

        public init(oid: String, subject: String) {
            self.oid = oid
            self.subject = subject
        }
    }

    /// Branches, tags and remote-tracking refs whose value changes, sorted
    /// by name. Other namespaces (`refs/stash`, notes, per-worktree refs)
    /// are not shown.
    public let refMoves: [RefMove]
    /// Where `HEAD` ends up when that differs from now: a symbolic target
    /// (`refs/heads/feature`) or a detached oid. Nil when unchanged.
    public let head: RefSnapshot.Head?
    /// Commits reachable after the undo from a branch, tag or remote-tracking
    /// ref (or a detached `HEAD`) that are not reachable from one now,
    /// newest first, at most `commitLimit`.
    public let returning: [Commit]
    /// Commits reachable now that no such ref reaches afterwards — still in
    /// the journal, so Redo brings them back. At most `commitLimit`.
    public let leaving: [Commit]
    /// Branches and tags that exist now but are not in the snapshot: the
    /// undo leaves them as they are (guide §11 decision 20). Short names.
    public let unrecorded: [String]
    /// Paths staged now (index differs from `HEAD`'s tree), sorted.
    public let stagedNow: [String]
    /// Paths staged afterwards, or nil when the entry recorded a conflicted
    /// index as raw bytes, which no tree diff can describe.
    public let stagedAfter: [String]?
    /// Paths with unstaged or untracked changes now, sorted.
    public let unstagedNow: [String]
    /// The same afterwards.
    public let unstagedAfter: [String]
    /// #0622: the files the first step would refuse to overwrite — empty
    /// when the undo will run.
    public let laterChanges: [String]
    /// This repository's remotes, sorted. Undo never contacts or changes
    /// them; a fetch's remote-tracking refs move locally, in `refMoves`.
    public let remotes: [String]

    /// The most commits each list carries.
    public static let commitLimit = 20

    public init(refMoves: [RefMove], head: RefSnapshot.Head?, returning: [Commit], leaving: [Commit],
                unrecorded: [String], stagedNow: [String], stagedAfter: [String]?,
                unstagedNow: [String], unstagedAfter: [String], laterChanges: [String],
                remotes: [String]) {
        self.refMoves = refMoves
        self.head = head
        self.returning = returning
        self.leaving = leaving
        self.unrecorded = unrecorded
        self.stagedNow = stagedNow
        self.stagedAfter = stagedAfter
        self.unstagedNow = unstagedNow
        self.unstagedAfter = unstagedAfter
        self.laterChanges = laterChanges
        self.remotes = remotes
    }

    /// The namespaces a preview shows.
    static let shownNamespaces = ["refs/heads/", "refs/tags/", "refs/remotes/"]

    /// Previews undoing from the present back to `finalStep`, whose walk
    /// starts by restoring `firstStep` (the same id for one step). Both must
    /// be entries of this worktree's journal.
    public static func preview(
        firstStep: JournalEntryID,
        finalStep: JournalEntryID,
        in context: WorktreeContext,
        git: GitProcess = GitProcess()
    ) throws -> JournalUndoPreview {
        let base = context.topLevel ?? context.gitDir
        let entries = try JournalAnchor.list(in: context, git: git)
        guard let final = entries.first(where: { $0.id == finalStep }) else {
            throw JournalRestore.Error.entryNotFound(finalStep)
        }
        guard let first = entries.first(where: { $0.id == firstStep }) else {
            throw JournalRestore.Error.entryNotFound(firstStep)
        }
        let finalMetadata = try JournalEntryMetadata(
            serialized: JournalAnchor.metadata(for: final.id, in: context, git: git))
        let firstMetadata = try JournalEntryMetadata(
            serialized: JournalAnchor.metadata(for: first.id, in: context, git: git))

        // Refs and HEAD: the target snapshot against now.
        let current = try RefSnapshot.capture(in: context, git: git)
        let target = try JournalRestore.refsSnapshot(of: finalStep, at: base, git: git)
        let currentValues = Dictionary(current.refs.map { ($0.name, $0.oid) }, uniquingKeysWith: { a, _ in a })
        let targetValues = Dictionary(target.refs.map { ($0.name, $0.oid) }, uniquingKeysWith: { a, _ in a })
        var moves: [RefMove] = []
        for entry in target.refs.sorted(by: { $0.name < $1.name }) where shown(entry.name) {
            let now = currentValues[entry.name]
            guard now != entry.oid else { continue }
            moves.append(RefMove(
                ref: entry.name, from: now, to: entry.oid,
                direction: try direction(from: now, to: entry.oid, at: base, git: git)))
        }
        let unrecorded = current.refs.map(\.name)
            .filter { ($0.hasPrefix("refs/heads/") || $0.hasPrefix("refs/tags/")) && targetValues[$0] == nil }
            .sorted()
            .map(shortName)

        // Commits: reachable from the shown refs (and a detached HEAD) on
        // one side and not the other.
        let after = tips(of: target)
        let now = tips(of: current)
        let returning = try commits(in: after, notIn: now, at: base, git: git)
        let leaving = try commits(in: now, notIn: after, at: base, git: git)

        // Staged and unstaged, now and afterwards.
        let currentIndex = try IndexSnapshot.capture(in: context, git: git)
        let currentWorktree = try WorktreeSnapshot.capture(in: context, git: git)
        let finalSlots = try JournalRestore.anchoredSlots(of: final, at: base, git: git)
        let afterIndex: IndexSnapshot? = switch finalMetadata.captured.index {
        case .tree: finalSlots[JournalAnchor.indexTreeEntryName].map { .tree(oid: $0) }
        case .raw: finalSlots[JournalAnchor.indexBlobTreeEntryName].map { .raw(blob: $0) }
        case .notCaptured: currentIndex
        }
        let finalWorktree: WorktreeSnapshot? = finalMetadata.captured.worktree == .notCaptured
            ? nil
            : JournalRestore.snapshot(in: finalSlots,
                                      commit: JournalAnchor.worktreeCommitTreeEntryName,
                                      untracked: JournalAnchor.untrackedTreeEntryName)
        let afterWorktree = finalWorktree ?? currentWorktree
        let stagedNow = try staged(head: headCommit(of: current), index: currentIndex, at: base, git: git) ?? []
        let stagedAfter = try afterIndex.flatMap {
            try staged(head: headCommit(of: target), index: $0, at: base, git: git)
        }
        let unstagedNow = try unstaged(index: currentIndex, worktree: currentWorktree, at: base, git: git)
        let unstagedAfter = try unstaged(index: afterIndex ?? currentIndex, worktree: afterWorktree,
                                         at: base, git: git)

        // #0622: the first step's refusal, the comparison restore makes.
        var laterChanges: [String] = []
        if firstMetadata.captured.worktree != .notCaptured,
           let firstWorktree = JournalRestore.snapshot(
               in: try JournalRestore.anchoredSlots(of: first, at: base, git: git),
               commit: JournalAnchor.worktreeCommitTreeEntryName,
               untracked: JournalAnchor.untrackedTreeEntryName),
           let newest = try newestEntry(in: entries, worktree: context.worktreeName, context: context, git: git),
           let outcome = JournalRestore.snapshot(
               in: try JournalRestore.anchoredSlots(of: newest, at: base, git: git),
               commit: JournalAnchor.outcomeWorktreeCommitTreeEntryName,
               untracked: JournalAnchor.outcomeUntrackedTreeEntryName) {
            laterChanges = try JournalRestore.laterChanges(
                since: outcome, current: currentWorktree, restoring: firstWorktree, at: base, git: git)
        }

        let remotes = try git.run(["remote"], workingDirectory: base).lines
            .filter { !$0.isEmpty }.sorted()

        return JournalUndoPreview(
            refMoves: moves,
            head: target.head == current.head ? nil : target.head,
            returning: returning, leaving: leaving, unrecorded: unrecorded,
            stagedNow: stagedNow, stagedAfter: stagedAfter,
            unstagedNow: unstagedNow, unstagedAfter: unstagedAfter,
            laterChanges: laterChanges, remotes: remotes)
    }

    // MARK: - Pieces

    static func shown(_ ref: String) -> Bool {
        shownNamespaces.contains { ref.hasPrefix($0) }
    }

    /// `main`, `v1.0`, `origin/main`.
    public static func shortName(_ ref: String) -> String {
        for prefix in shownNamespaces where ref.hasPrefix(prefix) {
            return String(ref.dropFirst(prefix.count))
        }
        return ref
    }

    static func direction(from now: String?, to new: String, at base: String,
                          git: GitProcess) throws -> RefMove.Direction {
        guard let now else { return .recreated }
        if try git.capture(["merge-base", "--is-ancestor", new, now], workingDirectory: base).exitCode == 0 {
            return .back
        }
        if try git.capture(["merge-base", "--is-ancestor", now, new], workingDirectory: base).exitCode == 0 {
            return .forward
        }
        return .moved
    }

    /// The oids the shown refs point at, plus a detached `HEAD`.
    static func tips(of snapshot: RefSnapshot) -> [String] {
        var oids = snapshot.refs.filter { shown($0.name) }.map(\.oid)
        if case let .detached(oid) = snapshot.head { oids.append(oid) }
        return Array(Set(oids)).sorted()
    }

    /// Commits reachable from `tips` and not from `excluded`, newest first.
    static func commits(in tips: [String], notIn excluded: [String], at base: String,
                        git: GitProcess) throws -> [Commit] {
        guard !tips.isEmpty else { return [] }
        let out = try git.run(
            ["log", "--format=%H%x09%s", "--max-count=\(commitLimit)"] + tips + ["--not"] + excluded + ["--"],
            workingDirectory: base)
        return out.lines.compactMap { line in
            guard let tab = line.firstIndex(of: "\t") else { return nil }
            return Commit(oid: String(line[..<tab]), subject: String(line[line.index(after: tab)...]))
        }
    }

    /// The commit `HEAD` resolves to in a snapshot, nil when unborn.
    static func headCommit(of snapshot: RefSnapshot) -> String? {
        switch snapshot.head {
        case let .detached(oid): oid
        case let .symbolic(target): snapshot.refs.first { $0.name == target }?.oid
        }
    }

    /// Paths whose staged content differs from `head`'s tree, or nil for a
    /// raw (conflicted) index.
    static func staged(head: String?, index: IndexSnapshot, at base: String,
                       git: GitProcess) throws -> [String]? {
        guard case let .tree(indexTree) = index else { return nil }
        guard let head else { return try paths(in: indexTree, at: base, git: git) }
        return try changedPaths(head, indexTree, at: base, git: git)
    }

    /// Paths whose file differs from the index, plus untracked files.
    static func unstaged(index: IndexSnapshot, worktree: WorktreeSnapshot, at base: String,
                         git: GitProcess) throws -> [String] {
        var result = Set(try paths(in: worktree.untrackedTree, at: base, git: git))
        if case let .tree(indexTree) = index {
            result.formUnion(try changedPaths(indexTree, worktree.commit, at: base, git: git))
        }
        return result.sorted()
    }

    static func changedPaths(_ a: String, _ b: String, at base: String, git: GitProcess) throws -> [String] {
        let out = try git.run(["diff-tree", "-r", "--name-only", "-z", a, b], workingDirectory: base)
        return out.standardOutput.split(separator: 0)
            .map { String(decoding: $0, as: UTF8.self) }.sorted()
    }

    static func paths(in tree: String, at base: String, git: GitProcess) throws -> [String] {
        let out = try git.run(["ls-tree", "-r", "--name-only", "-z", tree], workingDirectory: base)
        return out.standardOutput.split(separator: 0)
            .map { String(decoding: $0, as: UTF8.self) }.sorted()
    }

    /// The newest entry recorded in this worktree — the one whose outcome
    /// slots restore's step 4b compares against.
    static func newestEntry(in entries: [JournalAnchor.Entry], worktree: String?,
                            context: WorktreeContext, git: GitProcess) throws -> JournalAnchor.Entry? {
        for entry in entries.reversed() {
            let metadata = try JournalEntryMetadata(
                serialized: JournalAnchor.metadata(for: entry.id, in: context, git: git))
            if metadata.worktree.name == worktree { return entry }
        }
        return nil
    }
}
