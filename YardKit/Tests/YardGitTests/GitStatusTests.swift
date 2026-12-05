// GitStatusTests.swift — behavioural tests for the public `gitStatus` function.
//
// `WorktreeStatusTests.swift` exercises `WorktreeStatusParser` directly, feeding
// it hand-built porcelain bytes; it never calls `gitStatus` itself. That left
// `gitStatus(at:includeIgnored:git:)` (`WorktreeStatus.swift:424`) — its own
// argument construction and the `git status` invocation it wires up — with no
// test that could fail (#0245). This file closes that gap: it runs real git
// against real fixtures and asserts on the exact parsed result, the shape
// `ConflictsTests` already uses and the mutated review found missing here.

import Foundation
import Testing
@testable import YardGit

struct GitStatusTests {

    @Test("gitStatus(includeIgnored:) reveals a gitignored file only when true")
    func includeIgnoredRevealsGitignoredFile() throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }

        try repo.writeUntracked([
            ".gitignore": "ignored.txt\n",
            "ignored.txt": "secret\n",
        ])

        // Without --ignored: only the (untracked) .gitignore itself is
        // reported. The gitignored file must be absent, not merely "some
        // entries exist" — that is the assertion the flag had no coverage for.
        let withoutIgnored = try gitStatus(at: repo.url.path, includeIgnored: false)
        #expect(withoutIgnored.entries.map(\.path) == [".gitignore"])

        // With --ignored: the gitignored file now appears, reported via the
        // porcelain "!" record.
        let withIgnored = try gitStatus(at: repo.url.path, includeIgnored: true)
        #expect(withIgnored.entries.map(\.path) == [".gitignore", "ignored.txt"])

        let ignoredEntry = try #require(withIgnored.entries.first(where: { $0.path == "ignored.txt" }))
        #expect(ignoredEntry.worktree == .ignored)
        #expect(ignoredEntry.staged == .unmodified)
    }

    @Test("gitStatus reports the exact path of an untracked file, newline included")
    func reportsExactPathWithNewline() throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }

        // A path containing a literal newline round-trips only if the "-z"
        // NUL-terminated form is actually used; git's default LF-separated,
        // quoted-path output would mangle it into a C-quoted literal instead
        // of the real byte. `WorktreeListTests.newlineInPathRoundTrips` is the
        // precedent for this shape.
        let name = "has\nnewline.txt"
        try repo.writeUntracked([name: "content\n"])

        let status = try gitStatus(at: repo.url.path)

        // Exact path, not merely "some non-empty path" — the linear fixture's
        // tree is otherwise clean, so this is the only entry.
        #expect(status.entries.map(\.path) == [name])

        let entry = try #require(status.entries.first)
        #expect(entry.path == name)
        #expect(entry.worktree == .untracked)
        #expect(entry.staged == .unmodified)
    }

    @Test("gitStatus reports staged and unstaged states for tracked modifications")
    func reportsStagedAndUnstagedTrackedModifications() throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        let git = GitProcess()

        // Both files must be TRACKED before an edit reads as a modification --
        // an uncommitted new file is `?`, not `M`. Commit both first.
        try repo.writeUntracked([
            "staged.txt": "original staged\n",
            "unstaged.txt": "original unstaged\n",
        ])
        try git.run(["add", "staged.txt", "unstaged.txt"], workingDirectory: repo.url.path)
        try git.run(["commit", "-q", "-m", "track staged.txt and unstaged.txt"],
                    workingDirectory: repo.url.path)

        // staged.txt: modify AND stage the modification -- the `M.` case,
        // reported through `staged`.
        try "staged change\n".write(
            to: repo.url.appendingPathComponent("staged.txt"), atomically: true, encoding: .utf8)
        try git.run(["add", "staged.txt"], workingDirectory: repo.url.path)

        // unstaged.txt: modify WITHOUT staging -- the `.M` case, reported
        // through `worktree`.
        try "unstaged change\n".write(
            to: repo.url.appendingPathComponent("unstaged.txt"), atomically: true, encoding: .utf8)

        let status = try gitStatus(at: repo.url.path)

        // Exact entry set, not merely "some entries exist" -- the linear
        // fixture's tree is otherwise clean.
        #expect(Set(status.entries.map(\.path)) == ["staged.txt", "unstaged.txt"])

        let staged = try #require(status.entries.first(where: { $0.path == "staged.txt" }))
        #expect(staged.staged == .modified, "a staged modification must report staged as modified")
        #expect(staged.worktree == .unmodified, "a staged-only modification leaves the worktree side clean")

        let unstaged = try #require(status.entries.first(where: { $0.path == "unstaged.txt" }))
        #expect(unstaged.staged == .unmodified, "an unstaged modification must not report staged as modified")
        #expect(unstaged.worktree == .modified, "an unstaged modification must report worktree as modified")
    }

    @Test("gitStatus reports the original path of a staged rename")
    func reportsOriginalPathOfStagedRename() throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        let git = GitProcess()

        try repo.writeUntracked(["original.txt": "content\n"])
        try git.run(["add", "original.txt"], workingDirectory: repo.url.path)
        try git.run(["commit", "-q", "-m", "track original.txt"], workingDirectory: repo.url.path)

        // `git mv` renames on disk and stages the rename in one step -- git
        // detects it as a `2 R.` record with no explicit `-M` needed, since
        // the content is unchanged (measured: `status.renames` defaults on).
        try git.run(["mv", "original.txt", "renamed.txt"], workingDirectory: repo.url.path)

        let status = try gitStatus(at: repo.url.path)

        #expect(status.entries.map(\.path) == ["renamed.txt"])

        let renamed = try #require(status.entries.first)
        #expect(renamed.originalPath == "original.txt")
        #expect(renamed.originalPathBytes == Array("original.txt".utf8))
        #expect(renamed.staged == .renamed, "a rename reports its own R on the staged side (#0712)")
        #expect(renamed.worktree == .unmodified)
    }

    @Test("gitStatus reports a staged rename as R on the wire, and a worktree rename as .R (#0712)")
    func reportsRenameLettersOnBothSides() throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        let git = GitProcess()
        let path = repo.url.path

        try repo.writeUntracked([
            "staged-old.txt": "staged rename content\n",
            "worktree-old.txt": "a\nb\nc\nd\ne\n",
        ])
        try git.run(["add", "staged-old.txt", "worktree-old.txt"], workingDirectory: path)
        try git.run(["commit", "-q", "-m", "two files to rename"], workingDirectory: path)

        // Staged rename: `git mv` -> `2 R.`. Worktree rename: move on disk,
        // then `git add -N` the new name -> `2 .R` (measured 2026-12-05,
        // git 2.54.0: `2 .R N... 100644 100644 100644 <h> <h> R100
        // new.txt<TAB>old.txt`).
        try git.run(["mv", "staged-old.txt", "staged-new.txt"], workingDirectory: path)
        try FileManager.default.moveItem(
            atPath: repo.url.appending(path: "worktree-old.txt").path,
            toPath: repo.url.appending(path: "worktree-new.txt").path)
        try git.run(["add", "-N", "worktree-new.txt"], workingDirectory: path)

        let status = try gitStatus(at: path)
        let staged = try #require(status.entries.first { $0.path == "staged-new.txt" })
        #expect(staged.staged == .renamed)
        #expect(staged.worktree == .unmodified)
        #expect(staged.originalPath == "staged-old.txt")
        let worktree = try #require(status.entries.first { $0.path == "worktree-new.txt" })
        #expect(worktree.staged == .unmodified)
        #expect(worktree.worktree == .renamed)
        #expect(worktree.originalPath == "worktree-old.txt")

        // The wire letter is the porcelain letter: `"staged":"R"`, never `"M"`.
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let json = String(decoding: try encoder.encode(staged), as: UTF8.self)
        #expect(json == #"{"originalPath":"staged-old.txt","path":"staged-new.txt","staged":"R","worktree":"."}"#)
    }

    @Test("gitStatus does not throw on a repository configured for copy detection")
    func doesNotThrowOnCopyDetectionRepository() throws {
        // #0310: `status.renames=copies` makes real git emit a `2 C.` record
        // -- distinct from `EnumVocabularyCoverageTests`' alphabet table
        // (#0316), which feeds `WorktreeStatusParser` a hand-built, synthetic
        // `C.` record and so proves only that the character-to-state mapping
        // is right, never that real git's on-disk `C` record actually
        // decodes through `gitStatus`'s full pipeline (real `git status`
        // invocation, real `-z` framing) without throwing.
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        let git = GitProcess()

        // Copy detection is off by default; git only looks for copies when
        // asked. Scoped to this repository -- FixtureRepository never
        // touches global config.
        try git.run(["config", "status.renames", "copies"], workingDirectory: repo.url.path)

        try repo.writeUntracked(["original.txt": "aaaaaaaaaa\nbbbbbbbbbb\ncccccccccc\n"])
        try git.run(["add", "original.txt"], workingDirectory: repo.url.path)
        try git.run(["commit", "-q", "-m", "track original.txt"], workingDirectory: repo.url.path)

        // A copy git reports as a plain add unless its source is ALSO
        // modified -- measured 2026-08-18, git 2.50.1. Copy first, then
        // modify the source, then stage both.
        try FileManager.default.copyItem(
            at: repo.url.appendingPathComponent("original.txt"),
            to: repo.url.appendingPathComponent("copied.txt"))
        try "extra line to modify the source\n".append(
            to: repo.url.appendingPathComponent("original.txt"))
        try git.run(["add", "original.txt", "copied.txt"], workingDirectory: repo.url.path)

        // Verify the repository config actually provokes a `C` record from
        // plain git before trusting anything downstream -- a copy git
        // reports as `A` pins nothing. This is the *unpinned* invocation, so
        // it still sees the repository's own `status.renames=copies`.
        let porcelain = try git.run(["status", "--porcelain=v2"], workingDirectory: repo.url.path)
        #expect(
            porcelain.text.contains("C. N..."),
            "fixture did not provoke a copy record: \(porcelain.text)")

        // The behaviour under test: `gitStatus` must return the entry, not
        // throw. Since #0329, `gitStatus` unconditionally pins `-c
        // status.renames=true`, and a command-line `-c` always overrides a
        // repository-level `status.renames=copies` -- measured 2026-08-18,
        // git 2.50.1. So `gitStatus`'s own invocation no longer sees the
        // `copies` config this fixture sets, and the copy is reported as a
        // plain, uncorrelated add rather than a `C` record. Copy-record
        // *parsing* itself is unaffected and stays covered by
        // `EnumVocabularyCoverageTests`'s hand-built `C.` record (#0316);
        // this test's remaining job is only proving `gitStatus` does not
        // throw on this repository.
        let status = try gitStatus(at: repo.url.path)

        #expect(Set(status.entries.map(\.path)) == ["original.txt", "copied.txt"])

        let copy = try #require(status.entries.first(where: { $0.path == "copied.txt" }))
        #expect(copy.originalPath == nil, "the pinned status.renames=true no longer correlates the copy")
        #expect(copy.staged == .added, "with copy detection unreachable, the new file reports as a plain add")
        #expect(copy.worktree == .unmodified)

        let source = try #require(status.entries.first(where: { $0.path == "original.txt" }))
        #expect(source.staged == .modified, "the copy's modified source is reported separately")
    }

    @Test("gitStatus reports an untracked file under status.showUntrackedFiles=no, agreeing with whereAmI")
    func reportsUntrackedFileUnderShowUntrackedFilesNo() throws {
        // #0318: `gitStatus` lost every untracked file under
        // `status.showUntrackedFiles = no` because nothing pinned the
        // config, while `whereAmI`'s `untrackedCount` (`ls-files -o
        // --exclude-standard`, plumbing, config-blind) kept counting it --
        // the same contradiction #0296 was filed for between `wt new` and
        // `wt list`. This test asserts both that the file reappears and that
        // the two engine functions now agree about the same worktree.
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        let git = GitProcess()

        try git.run(
            ["config", "status.showUntrackedFiles", "no"], workingDirectory: repo.url.path)
        try repo.writeUntracked(["newfile.txt": "content\n"])

        // Verify the config actually bites before trusting anything
        // downstream: plain `git status --porcelain=v2` (no -c pin) under
        // this config must omit the untracked file entirely -- the measured
        // baseline the issue records.
        let plain = try git.run(["status", "--porcelain=v2"], workingDirectory: repo.url.path)
        #expect(
            plain.text.isEmpty,
            "fixture did not provoke the config: status.showUntrackedFiles=no left plain porcelain non-empty: \(plain.text)")

        // The behaviour under test: gitStatus pins the config itself and
        // must still report the file.
        let status = try gitStatus(at: repo.url.path)
        #expect(status.entries.map(\.path) == ["newfile.txt"])

        let untracked = try #require(status.entries.first)
        #expect(untracked.worktree == .untracked)
        #expect(untracked.staged == .unmodified)

        // The user-visible harm: assert the two engine functions agree,
        // not just that gitStatus recovered. A single-function assertion
        // would miss the contradiction #0318 found.
        let where_ = try whereAmI(path: repo.url.path)
        #expect(where_.untrackedCount == 1)
        #expect(
            where_.untrackedCount == status.entries.count,
            "whereAmI and gitStatus disagree about the same worktree under status.showUntrackedFiles=no: untrackedCount=\(where_.untrackedCount), gitStatus entries=\(status.entries.count)")
    }

    @Test("gitStatus reports one rename record, not an add/delete pair, under status.renames=false")
    func reportsOneRenameRecordUnderStatusRenamesFalse() throws {
        // #0329: `gitStatus`'s payload changed shape under a user's
        // `status.renames=false` or `diff.renames=false` (`status.renames`
        // falls back to `diff.renames`) -- one `2 R.` entry with
        // `originalPath` became two separate entries, `1 A.` and `1 D.`, with
        // no rename correlation at all. Both keys are set so it is clear
        // neither one alone is doing the work.
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        let git = GitProcess()

        try git.run(["config", "status.renames", "false"], workingDirectory: repo.url.path)
        try git.run(["config", "diff.renames", "false"], workingDirectory: repo.url.path)

        try repo.writeUntracked(["old.txt": "content\n"])
        try git.run(["add", "old.txt"], workingDirectory: repo.url.path)
        try git.run(["commit", "-q", "-m", "track old.txt"], workingDirectory: repo.url.path)

        try git.run(["mv", "old.txt", "new.txt"], workingDirectory: repo.url.path)

        // Verify the config actually bites before trusting anything
        // downstream: plain `git status --porcelain=v2` (no -c pin) under
        // this config must report the rename as two disjoint records, not
        // one -- the measured baseline the issue records.
        let plain = try git.run(["status", "--porcelain=v2"], workingDirectory: repo.url.path)
        let plainLines = plain.text.split(separator: "\n").filter { !$0.isEmpty }
        #expect(
            plainLines.count == 2,
            "fixture did not provoke the config: status.renames=false left plain porcelain with \(plainLines.count) line(s), not 2: \(plain.text)")

        // The behaviour under test: gitStatus pins the config itself and
        // must still report a single rename entry.
        let status = try gitStatus(at: repo.url.path)

        #expect(status.entries.count == 1, "the config-blind gitStatus must still report one rename entry")
        let renamed = try #require(status.entries.first)
        #expect(renamed.path == "new.txt")
        #expect(renamed.originalPath == "old.txt")
        #expect(renamed.staged == .renamed, "a rename reports its own R on the staged side (#0712)")
        #expect(renamed.worktree == .unmodified)
    }
}

private extension String {
    /// Appends to an existing file's contents. `String.write(to:atomically:encoding:)`
    /// always overwrites, so the fixture's "modify the source too" step needs this instead.
    func append(to url: URL) throws {
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        handle.seekToEndOfFile()
        handle.write(Data(utf8))
    }
}
