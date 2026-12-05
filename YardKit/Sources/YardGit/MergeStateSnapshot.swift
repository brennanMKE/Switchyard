// MergeStateSnapshot.swift — capture and restore an in-progress merge, revert or cherry-pick (#0705)

import Foundation

/// The state git leaves behind a merge, revert or cherry-pick that stopped
/// on conflicts: the pseudo-refs and message files that make `git status`
/// say "You have unmerged paths … use git merge --abort" and make the next
/// `git commit` a merge.
///
/// `SequencerSnapshot` covers the rebase directories only. Without this
/// piece an undo of a conflicted `merge` put back the refs, index and
/// worktree and left `MERGE_HEAD` behind, so `whereami` read `isMidMerge`
/// with nothing conflicted and the next `git commit` recorded a merge with
/// a stale second parent (#0705, measured).
///
/// **Two storage classes, measured on git 2.54.0 in both ref formats:**
///
/// - `MERGE_HEAD`, `MERGE_MODE`, `MERGE_MSG` are always plain files in the
///   worktree's `$GIT_DIR`. `MERGE_HEAD` is a special ref `update-ref`
///   refuses (`refusing to update pseudoref 'MERGE_HEAD'`, exit 1 to
///   delete, 128 to write), so it is read and written as a file, the path
///   resolved through `git rev-parse --git-path`, like the sequencer
///   directory — the file *is* the state.
/// - `AUTO_MERGE`, `CHERRY_PICK_HEAD`, `REVERT_HEAD` are pseudo-refs: files
///   under the files backend, **records inside the reftable** under
///   reftable — a conflicted cherry-pick there leaves no `CHERRY_PICK_HEAD`
///   file at all. So they go through `rev-parse --verify` and `update-ref`,
///   which work in both formats (measured: `update-ref AUTO_MERGE <tree>`
///   exit 0; `update-ref -d` of an absent one exit 0).
///
/// `ORIG_HEAD` is not part of it: `git merge --abort` leaves it too.
public struct MergeStateSnapshot: Equatable, Sendable {

    /// Pieces stored as files, whatever the ref format.
    public static let fileNames = ["MERGE_HEAD", "MERGE_MODE", "MERGE_MSG"]
    /// Pieces stored as pseudo-refs.
    public static let refNames = ["AUTO_MERGE", "CHERRY_PICK_HEAD", "REVERT_HEAD"]

    /// Piece name to its bytes: a file's bytes verbatim, a pseudo-ref's oid
    /// followed by a newline. Absent pieces are absent keys.
    public let pieces: [String: Data]

    public init(pieces: [String: Data]) {
        self.pieces = pieces
    }

    /// True when no merge, revert or cherry-pick is in progress.
    public var isEmpty: Bool { pieces.isEmpty }

    public enum Error: Swift.Error, Equatable, Sendable, CustomStringConvertible {
        case unreadable(path: String, detail: String)
        case restoreFailed(path: String, detail: String)
        case malformedPlumbingOutput(command: String)

        public var description: String {
            switch self {
            case let .unreadable(path, detail):
                "cannot read merge state at \(path): \(detail)"
            case let .restoreFailed(path, detail):
                "cannot restore merge state to \(path): \(detail)"
            case let .malformedPlumbingOutput(command):
                "\(command) printed no object id"
            }
        }
    }

    /// Captures the merge state of `context`'s worktree. Empty when nothing
    /// is in progress — never nil, so an entry can record "none".
    public static func capture(
        in context: WorktreeContext,
        git: GitProcess = GitProcess()
    ) throws -> MergeStateSnapshot {
        var pieces: [String: Data] = [:]
        for name in fileNames {
            let path = try context.path(for: name, git: git)
            guard FileManager.default.fileExists(atPath: path) else { continue }
            do {
                pieces[name] = try Data(contentsOf: URL(fileURLWithPath: path))
            } catch {
                throw Error.unreadable(path: path, detail: String(describing: error))
            }
        }
        // Run from this worktree, so a pseudo-ref resolves to its own
        // per-worktree value; `--quiet` makes an absent one exit 1, silent.
        let base = context.topLevel ?? context.gitDir
        for name in refNames {
            let out = try git.capture(["rev-parse", "--verify", "--quiet", name],
                                      workingDirectory: base)
            if out.exitCode == 0, let oid = out.lines.first, !oid.isEmpty {
                pieces[name] = Data((oid + "\n").utf8)
            }
        }
        return MergeStateSnapshot(pieces: pieces)
    }

    /// Writes the pieces as one tree — a blob per piece, named by it — and
    /// returns its oid. The empty state writes the empty tree, which is
    /// what lets an entry record "nothing in progress" rather than "not
    /// captured".
    public func writeTree(at base: String, git: GitProcess = GitProcess()) throws -> String {
        var lines = ""
        for name in pieces.keys.sorted() {
            let blob = try Self.singleOID(
                of: git.run(["hash-object", "-w", "--stdin"],
                            workingDirectory: base, standardInput: pieces[name] ?? Data()),
                command: "hash-object")
            lines += "100644 blob \(blob)\t\(name)\n"
        }
        return try Self.singleOID(
            of: git.run(["mktree"], workingDirectory: base, standardInput: Data(lines.utf8)),
            command: "mktree")
    }

    /// Reads a tree `writeTree` wrote back into a snapshot. Names outside
    /// `fileNames` and `refNames` are ignored, so a later build's extra
    /// piece cannot be written somewhere this one does not know.
    public static func read(tree: String, at base: String,
                            git: GitProcess = GitProcess()) throws -> MergeStateSnapshot {
        var pieces: [String: Data] = [:]
        let known = Set(fileNames + refNames)
        let listing = try git.run(["ls-tree", "-z", tree], workingDirectory: base)
        for record in listing.standardOutput.split(separator: 0) {
            guard let line = String(data: Data(record), encoding: .utf8),
                  let tab = line.firstIndex(of: "\t") else { continue }
            let name = String(line[line.index(after: tab)...])
            let fields = line[..<tab].split(separator: " ")
            guard known.contains(name), fields.count >= 3 else { continue }
            pieces[name] = try git.run(["cat-file", "blob", String(fields[2])],
                                       workingDirectory: base).standardOutput
        }
        return MergeStateSnapshot(pieces: pieces)
    }

    /// Makes the worktree's merge state exactly this snapshot: every piece
    /// it lacks is removed, every piece it holds is written. Returns whether
    /// anything changed, so a caller reports the piece only when it did.
    @discardableResult
    public func restore(in context: WorktreeContext,
                        git: GitProcess = GitProcess()) throws -> Bool {
        let current = try Self.capture(in: context, git: git)
        guard current != self else { return false }
        let base = context.topLevel ?? context.gitDir
        let fm = FileManager.default
        for name in Self.fileNames where current.pieces[name] != pieces[name] {
            let path = try context.path(for: name, git: git)
            do {
                if let bytes = pieces[name] {
                    try bytes.write(to: URL(fileURLWithPath: path), options: .atomic)
                } else if fm.fileExists(atPath: path) {
                    try fm.removeItem(atPath: path)
                }
            } catch {
                throw Error.restoreFailed(path: path, detail: String(describing: error))
            }
        }
        for name in Self.refNames where current.pieces[name] != pieces[name] {
            if let bytes = pieces[name] {
                let oid = String(decoding: bytes, as: UTF8.self)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                try git.run(["update-ref", name, oid], workingDirectory: base)
            } else {
                try git.run(["update-ref", "-d", name], workingDirectory: base)
            }
        }
        return true
    }

    private static func singleOID(of output: GitProcess.Output, command: String) throws -> String {
        guard let oid = output.lines.first, !oid.isEmpty else {
            throw Error.malformedPlumbingOutput(command: command)
        }
        return oid
    }
}

extension MergeStateSnapshot.Error: ExitClassCarrying {
    public var exitClass: ExitClass { .repositoryError }
}
