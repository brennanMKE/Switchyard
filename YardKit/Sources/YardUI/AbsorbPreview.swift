// AbsorbPreview.swift
//
// #0628 (guide §11 decision 50): what Fix Up into Earlier Commits… shows
// before it runs — which earlier commit receives which staged hunk, and
// which hunks stay staged and why. It is `Absorb.run(dryRun: true)`'s plan
// joined with the staged hunks' headers and the target commits' subjects.
// Pure, so `AbsorbPreviewTests` reaches it without a view.

import Foundation
import YardGit

public nonisolated struct AbsorbPreview: Equatable, Sendable {

    /// One staged hunk as the sheet lists it.
    public nonisolated struct HunkLine: Equatable, Sendable, Identifiable {
        /// The hunk's id from the staged listing.
        public let id: String
        public let path: String
        /// The `@@ … @@` line, or "" when the staged listing no longer has
        /// the hunk.
        public let header: String
    }

    /// One earlier commit and the hunks it receives.
    public nonisolated struct Target: Equatable, Sendable, Identifiable {
        /// The full oid.
        public let id: String
        public let subject: String
        public let hunks: [HunkLine]
        public var shortID: String { String(id.prefix(7)) }
    }

    /// A hunk with no confident target: it stays staged.
    public nonisolated struct Leftover: Equatable, Sendable, Identifiable {
        public let hunk: HunkLine
        public let reason: String
        public var id: String { hunk.id }
    }

    /// The receiving commits, in `commits` order (newest first, as
    /// `loadAbsorbPreview` reads them), then any `commits` did not name.
    public let targets: [Target]
    public let leftStaged: [Leftover]

    /// `plan` is a dry run's; `staged` the staged listing it was planned
    /// from; `commits` each target's oid and subject.
    public init(plan: AbsorbPlan, staged: [FileDiff], commits: [(oid: String, subject: String)]) {
        let headers = Dictionary(
            staged.flatMap { file in file.hunks.map { ($0.id, $0.header) } },
            uniquingKeysWith: { first, _ in first })
        func line(_ outcome: AbsorbHunkOutcome) -> HunkLine {
            HunkLine(id: outcome.hunkID, path: outcome.path, header: headers[outcome.hunkID] ?? "")
        }
        var order = commits.map(\.oid)
        for oid in plan.confident.compactMap(\.target) where !order.contains(oid) {
            order.append(oid)
        }
        let subjects = Dictionary(commits.map { ($0.oid, $0.subject) }, uniquingKeysWith: { first, _ in first })
        targets = order.compactMap { oid in
            let hunks = plan.confident.filter { $0.target == oid }.map(line)
            return hunks.isEmpty ? nil : Target(id: oid, subject: subjects[oid] ?? "", hunks: hunks)
        }
        leftStaged = plan.unconfident.map { Leftover(hunk: line($0), reason: $0.reason ?? "") }
    }

    /// How many hunks the fix-up moves.
    public var movedCount: Int { targets.reduce(0) { $0 + $1.hunks.count } }

    /// The confirm button's title, e.g. "Fix Up 2 Hunks".
    public var confirmTitle: String {
        movedCount == 1 ? "Fix Up 1 Hunk" : "Fix Up \(movedCount) Hunks"
    }

    /// The line under the sheet's title.
    public var summary: String {
        let hunks = movedCount == 1 ? "1 staged hunk" : "\(movedCount) staged hunks"
        let commits = targets.count == 1 ? "1 earlier commit" : "\(targets.count) earlier commits"
        let moved = movedCount == 0
            ? "No staged hunk has one earlier commit that last touched all its lines."
            : "\(hunks) will be folded into \(commits)."
        guard !leftStaged.isEmpty else { return moved }
        let left = leftStaged.count == 1 ? "1 hunk stays staged." : "\(leftStaged.count) hunks stay staged."
        return "\(moved) \(left)"
    }
}

/// #0628: plans the fix-up without touching the repository —
/// `Absorb.run(dryRun: true)` writes no index, commit, ref or journal
/// entry — and reads the staged headers and the targets' subjects.
/// `@concurrent` because the dry run blocks in `git blame` subprocesses.
@concurrent
public func loadAbsorbPreview(at path: String) async throws -> AbsorbPreview {
    let plan = try Absorb.run(dryRun: true, at: path).plan
    let staged = try await listHunks(at: path, area: .staged)
    var oids: [String] = []
    for oid in plan.confident.compactMap(\.target) where !oids.contains(oid) {
        oids.append(oid)
    }
    var commits: [(oid: String, subject: String)] = []
    if !oids.isEmpty {
        // Newest first: fewest commits between the target and HEAD. Commit
        // dates can tie, so `--no-walk`'s date order is not used; the
        // distances are bounded by the commits absorb rewrites anyway.
        let git = GitProcess()
        var distance: [String: Int] = [:]
        for oid in oids {
            let count = try await git.run(["rev-list", "--count", "\(oid)..HEAD"], workingDirectory: path)
            distance[oid] = Int(count.text.trimmingCharacters(in: .whitespacesAndNewlines)) ?? .max
        }
        oids.sort { distance[$0, default: .max] < distance[$1, default: .max] }
        let output = try await git.run(
            ["log", "--no-walk=unsorted", "--format=%H%x09%s"] + oids, workingDirectory: path)
        for row in output.lines {
            let parts = row.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
            guard let oid = parts.first else { continue }
            commits.append((String(oid), parts.count > 1 ? String(parts[1]) : ""))
        }
    }
    return AbsorbPreview(plan: plan, staged: staged, commits: commits)
}
