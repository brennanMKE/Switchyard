// WhereAmIUntrackedCountTests.swift — untrackedCount does not depend on the current directory (#0710)

import Foundation
import Testing
@testable import YardGit

struct WhereAmIUntrackedCountTests {

    private let git = GitProcess()

    /// The CLI test pass's shape plus a tracked directory: untracked
    /// `untracked.txt`, `with space.txt`, `ünï.txt` at the root,
    /// `sub/dir/q.txt` in a wholly untracked directory, and
    /// `tracked/new.txt` beside a tracked file. `gitStatus` lists five `?`
    /// entries: `sub/` once, the rest one each.
    private func untrackedRepo(_ format: FixtureRepository.RefFormat) throws -> FixtureRepository {
        var repo = try FixtureRepository(refFormat: format)
        try repo.build([.init("base", files: ["tracked/t.txt": "t\n"])])
        try FileManager.default.createDirectory(
            at: repo.url.appending(path: "sub/dir"), withIntermediateDirectories: true)
        try repo.writeUntracked([
            "untracked.txt": "u\n",
            "with space.txt": "w\n",
            "ünï.txt": "x\n",
            "sub/dir/q.txt": "q\n",
            "tracked/new.txt": "n\n",
        ])
        return repo
    }

    private func statusUntrackedCount(_ repo: FixtureRepository) throws -> Int {
        try gitStatus(at: repo.url.path).entries.filter { $0.worktree == .untracked }.count
    }

    @Test(arguments: FixtureRepository.RefFormat.supported())
    func untrackedCountIsTheSameFromEveryDirectoryAndMatchesStatus(
        format: FixtureRepository.RefFormat
    ) throws {
        let repo = try untrackedRepo(format)
        defer { repo.destroy() }

        let expected = try statusUntrackedCount(repo)
        #expect(expected == 5)

        for directory in ["", "sub", "sub/dir", "tracked"] {
            let path = directory.isEmpty ? repo.url.path : repo.url.appending(path: directory).path
            #expect(try whereAmI(path: path, git: git).untrackedCount == expected,
                    "from \(directory.isEmpty ? "the root" : directory)")
        }
    }

    /// A second file in the untracked directory does not change the count:
    /// the directory is still one `?` entry. The old probe went from 1 to 2
    /// here when run from `sub/dir`.
    @Test func aSecondFileInAnUntrackedDirectoryStillCountsTheDirectoryOnce() throws {
        let repo = try untrackedRepo(.files)
        defer { repo.destroy() }
        try repo.writeUntracked(["sub/dir/z.txt": "z\n"])

        let fromSubdirectory = repo.url.appending(path: "sub/dir").path
        #expect(try whereAmI(path: fromSubdirectory, git: git).untrackedCount == 5)
        #expect(try statusUntrackedCount(repo) == 5)
    }

    @Test func theAsyncWhereAmICountsFromTheTopLevelToo() async throws {
        let repo = try untrackedRepo(.files)
        defer { repo.destroy() }

        let result: WhereAmI = try await whereAmI(
            path: repo.url.appending(path: "sub/dir").path, git: git)
        #expect(result.untrackedCount == 5)
    }
}
