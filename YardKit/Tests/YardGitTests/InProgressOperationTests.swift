// InProgressOperationTests.swift — which git operation owns an unmerged index (#0720)

import Foundation
import Testing
@testable import YardGit

struct InProgressOperationTests {

    private let git = GitProcess()

    /// `main` and `feature` both edit line 1 of `f.txt` from `base`; `main`
    /// edits it again in `later`, so reverting `ours` conflicts too.
    private func divergent(_ format: FixtureRepository.RefFormat) throws -> FixtureRepository {
        var repo = try FixtureRepository(refFormat: format)
        try repo.build([
            .init("base", files: ["f.txt": "base\n"]),
            .init("ours", files: ["f.txt": "ours\n"]),
            .init("later", files: ["f.txt": "later\n"]),
            .init("theirs", parents: ["base"], files: ["f.txt": "theirs\n"]),
        ])
        try repo.branch("feature", at: "theirs")
        try repo.checkout("main")
        return repo
    }

    @Test func aCleanRepositoryHasNone() throws {
        let repo = try divergent(.files)
        defer { repo.destroy() }
        #expect(try inProgressOperation(at: repo.url.path) == nil)
    }

    /// Each stopped operation is named by its own `--abort` verb — and the
    /// cherry-pick and revert under reftable, where their pseudo-refs are
    /// no files (#0705's measurement).
    @Test(arguments: FixtureRepository.RefFormat.supported())
    func eachStoppedOperationIsNamed(format: FixtureRepository.RefFormat) throws {
        for (command, expected) in [(["merge", "feature"], "merge"),
                                    (["cherry-pick", "feature"], "cherry-pick"),
                                    (["revert", "--no-edit", "main~1"], "revert"),
                                    (["rebase", "feature"], "rebase")] {
            let repo = try divergent(format)
            defer { repo.destroy() }
            let stopped = try git.capture(command, workingDirectory: repo.url.path)
            #expect(stopped.exitCode != 0, "\(command) must stop on the conflict")
            #expect(try inProgressOperation(at: repo.url.path) == expected, "after \(command)")
        }
    }
}
