// WhereAmIPseudoRefTests.swift — cherry-pick and revert detection in both ref formats (#0724)

import Foundation
import Testing
@testable import YardGit

struct WhereAmIPseudoRefTests {

    private let git = GitProcess()

    /// base → ours (f.txt = "ours") and base → theirs (f.txt = "theirs"),
    /// HEAD detached at ours, then `cherry-pick theirs`, which conflicts.
    /// Under reftable `CHERRY_PICK_HEAD` lives in the ref table and the
    /// `--git-path` file never exists — measured git 2.54.0 (#0724) — so the
    /// old `fileExists` probe reported false there.
    @Test(arguments: FixtureRepository.RefFormat.supported())
    func aConflictedCherryPickIsReportedInEveryRefFormat(
        format: FixtureRepository.RefFormat
    ) async throws {
        var repo = try FixtureRepository(refFormat: format)
        defer { repo.destroy() }
        try repo.build([FixtureRepository.Commit("base", files: ["f.txt": "original\n"])])
        try repo.build([FixtureRepository.Commit("ours", parents: ["base"], files: ["f.txt": "ours\n"])])
        try repo.build([FixtureRepository.Commit("theirs", parents: ["base"], files: ["f.txt": "theirs\n"])])
        try repo.checkoutDetached(try #require(repo.oids["ours"]))

        let pick = try await git.capture(
            ["cherry-pick", try #require(repo.oids["theirs"])], workingDirectory: repo.url.path)
        #expect(pick.exitCode != 0, "the cherry-pick must conflict, or this pins nothing")
        #expect(repo.hasConflicts, "the fixture must hold unmerged entries")

        func syncWhereAmI(path: String) throws -> WhereAmI {
            try whereAmI(path: path, git: git)
        }
        let r = try syncWhereAmI(path: repo.url.path)
        #expect(r.isMidCherryPick, "sync whereAmI reports the cherry-pick (\(format))")
        #expect(!r.isMidRevert, "a cherry-pick is not a revert (\(format))")
        #expect(!r.isMidMerge)

        let rAsync: WhereAmI = try await whereAmI(path: repo.url.path, git: git)
        #expect(rAsync.isMidCherryPick, "async whereAmI reports the cherry-pick (\(format))")
        #expect(!rAsync.isMidRevert, "async: a cherry-pick is not a revert (\(format))")

        _ = try? await git.run(["cherry-pick", "--abort"], workingDirectory: repo.url.path)
        let after = try syncWhereAmI(path: repo.url.path)
        #expect(!after.isMidCherryPick, "the flag clears once the cherry-pick is aborted (\(format))")
    }

    /// a → b → c editing one file, then `revert --no-edit HEAD~1`, which
    /// conflicts and leaves `REVERT_HEAD` — a file under files, a ref-table
    /// entry under reftable (measured git 2.54.0, #0724).
    @Test(arguments: FixtureRepository.RefFormat.supported())
    func aConflictedRevertIsReportedInEveryRefFormat(
        format: FixtureRepository.RefFormat
    ) async throws {
        var repo = try FixtureRepository(refFormat: format)
        defer { repo.destroy() }
        try repo.build([
            FixtureRepository.Commit("a", files: ["f.txt": "a\n"]),
            FixtureRepository.Commit("b", parents: ["a"], files: ["f.txt": "b\n"]),
            FixtureRepository.Commit("c", parents: ["b"], files: ["f.txt": "c\n"]),
        ])

        let revert = try await git.capture(
            ["revert", "--no-edit", "HEAD~1"], workingDirectory: repo.url.path)
        #expect(revert.exitCode != 0, "the revert must conflict, or this pins nothing")
        #expect(repo.hasConflicts, "the fixture must hold unmerged entries")

        func syncWhereAmI(path: String) throws -> WhereAmI {
            try whereAmI(path: path, git: git)
        }
        let r = try syncWhereAmI(path: repo.url.path)
        #expect(r.isMidRevert, "sync whereAmI reports the revert (\(format))")
        #expect(!r.isMidCherryPick, "a revert is not a cherry-pick (\(format))")
        #expect(!r.isMidMerge)

        let rAsync: WhereAmI = try await whereAmI(path: repo.url.path, git: git)
        #expect(rAsync.isMidRevert, "async whereAmI reports the revert (\(format))")
        #expect(!rAsync.isMidCherryPick, "async: a revert is not a cherry-pick (\(format))")

        _ = try? await git.run(["revert", "--abort"], workingDirectory: repo.url.path)
        let after = try syncWhereAmI(path: repo.url.path)
        #expect(!after.isMidRevert, "the flag clears once the revert is aborted (\(format))")
    }
}
