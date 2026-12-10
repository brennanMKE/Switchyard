// OwnRewriteMapping.swift — attach a rewrite's own old→new mapping to its
// journal entry, so rewrite-diff can serve it (#0715, #0727)

import Foundation

/// The attach half of every rewrite Switchyard performs itself: reword,
/// drop, reorder and rebase-onto (#0715), and split, squash, fixup, absorb
/// and amend (#0727). Each knows exactly which commits it replaced, so it
/// writes that mapping onto the journal entry `JournalCheckpoint.around`
/// wrote — the same `RewriteMapping` shape #0221's hook path attaches, with
/// the operation name as its `source`.
enum OwnRewriteMapping {

    /// Attaches `rewrites` (oldest first, git's `post-rewrite` order) to the
    /// journal entry the scoped `git` carries.
    ///
    /// **Best-effort, never thrown.** The ref has already moved when this
    /// runs: the rewrite succeeded, and a metadata write that fails must not
    /// report it as failed. A missing mapping degrades to `rewrite-diff`'s
    /// own typed `noRewriteMapping` refusal.
    ///
    /// **A mapping already on the entry wins.** `commit --amend` and the
    /// autosquash `rebase` absorb runs fire `post-rewrite`; when the hook is
    /// installed it attaches git's own mapping to this same entry before
    /// this runs, and composing an identical mapping onto it would duplicate
    /// every pair.
    static func attach(
        _ rewrites: [PostRewrite.Rewrite],
        source: String,
        at path: String,
        git: GitProcess
    ) {
        guard let entryID = git.journalEntryID, !rewrites.isEmpty,
              let context = try? WorktreeContext.resolve(path: path, git: git),
              let stored = try? JournalAnchor.metadata(for: entryID, in: context, git: git),
              let existing = try? JournalEntryMetadata(serialized: stored),
              existing.rewrite == nil,
              let updated = try? existing.attachingRewrite(
                  JournalEntryMetadata.RewriteMapping(source: source, rewrites: rewrites)
              ).serialized()
        else { return }
        _ = try? JournalAnchor.updateMetadata(updated, for: entryID, in: context, git: git)
    }

    /// Pairs two commit lists positionally — the old commits a replay
    /// consumed and the new ones it produced, both oldest first. `nil` when
    /// the counts disagree, so a mis-paired mapping is never attached; a
    /// pair whose oid did not change is dropped, since nothing was
    /// rewritten.
    static func positionalPairs(old: [String], new: [String]) -> [PostRewrite.Rewrite]? {
        guard old.count == new.count else { return nil }
        return zip(old, new)
            .filter { $0 != $1 }
            .map { PostRewrite.Rewrite(oldOid: $0, newOid: $1) }
    }

    /// `rev-list --reverse <range>`, oldest first; `nil` on any failure.
    static func commits(
        _ range: String, at path: String, git: GitProcess, extraEnvironment: [String: String]
    ) -> [String]? {
        try? git.run(
            ["rev-list", "--reverse", range],
            workingDirectory: path, extraEnvironment: extraEnvironment
        ).lines
    }
}
