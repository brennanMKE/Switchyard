// JournalLabelWorkingTreeTests.swift — working-tree, ref and remote operations
// record a subject in the journal entry's label (#0647)
//
// NO NETWORK: the only remote is a bare repository in a temporary directory.
// NO SIGNING KEY: FixtureRepository sets commit.gpgsign=false and the
// hermetic environment blanks global and system config.

import Foundation
import Testing
@testable import YardGit

private let hermetic = ["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_SYSTEM": "/dev/null"]

/// One commit on `main` holding `a.txt` and `b.txt`.
private func twoFileRepo(_ format: FixtureRepository.RefFormat = .files) throws -> FixtureRepository {
    var repo = try FixtureRepository(refFormat: format)
    try repo.build([.init("base", files: ["a.txt": "one\n", "b.txt": "one\n"])])
    return repo
}

/// The newest journal entry's `label`.
private func newestLabel(_ repo: FixtureRepository) throws -> String? {
    let ctx = try WorktreeContext.resolve(path: repo.url.path)
    return try JournalList.list(in: ctx).items.last?.metadata?.label
}

private func modifyBoth(_ repo: FixtureRepository) throws {
    try "two\n".write(toFile: repo.url.path + "/a.txt", atomically: true, encoding: .utf8)
    try "two\n".write(toFile: repo.url.path + "/b.txt", atomically: true, encoding: .utf8)
}

// MARK: - The helpers

@Test func pathsLabelIsTheFirstPathPlusACountOfTheRest() {
    #expect(JournalLabel.paths([]) == nil)
    #expect(JournalLabel.paths(["a.txt"]) == "a.txt")
    #expect(JournalLabel.paths(["a.txt", "b.txt", "c.txt"]) == "a.txt +2 more")
}

@Test func countLabelPluralizesAllButOne() {
    #expect(JournalLabel.count(1, "hunk") == "1 hunk")
    #expect(JournalLabel.count(3, "hunk") == "3 hunks")
    #expect(JournalLabel.count(2, "line") == "2 lines")
}

@Test func remoteBranchLabelDropsRefsHeads() {
    #expect(JournalLabel.remoteBranch("origin", ref: "refs/heads/main") == "origin/main")
    #expect(JournalLabel.remoteBranch("origin", ref: "refs/heads/team/x") == "origin/team/x")
    #expect(JournalLabel.remoteBranch("origin", ref: "refs/tags/v1") == "origin/refs/tags/v1")
}

// MARK: - Staging and discard: paths, or a count of hunks / lines

@Test func pathStagingAndUnstagingRecordThePaths() throws {
    let repo = try twoFileRepo()
    defer { repo.destroy() }
    try modifyBoth(repo)

    try stagePaths(["a.txt"], at: repo.url.path)
    #expect(try newestLabel(repo) == "a.txt")
    try unstagePaths(["a.txt", "b.txt"], at: repo.url.path)
    #expect(try newestLabel(repo) == "a.txt +1 more")
}

@Test func hunkStagingUnstagingAndDiscardRecordAHunkCount() throws {
    let repo = try twoFileRepo()
    defer { repo.destroy() }
    try modifyBoth(repo)
    let ids = try listHunks(at: repo.url.path, area: .unstaged).flatMap(\.hunks).map(\.id)
    #expect(ids.count == 2)

    try stageHunks(ids: ids, at: repo.url.path)
    #expect(try newestLabel(repo) == "2 hunks")

    let staged = try listHunks(at: repo.url.path, area: .staged).flatMap(\.hunks).map(\.id)
    try unstageHunks(ids: [staged[0]], at: repo.url.path)
    #expect(try newestLabel(repo) == "1 hunk")

    let unstaged = try listHunks(at: repo.url.path, area: .unstaged).flatMap(\.hunks).map(\.id)
    try DiscardChanges.discardHunks(ids: [unstaged[0]], at: repo.url.path)
    #expect(try newestLabel(repo) == "1 hunk")
}

@Test func lineStagingRecordsALineCount() throws {
    let repo = try twoFileRepo()
    defer { repo.destroy() }
    try modifyBoth(repo)
    // a.txt's hunk body is ["-one", "+two"]: both are changed lines.
    let hunk = try #require(try listHunks(at: repo.url.path, area: .unstaged).first?.hunks.first)

    try stageLines(hunkID: hunk.id, lines: [0, 1], at: repo.url.path)

    #expect(try newestLabel(repo) == "2 lines")
}

@Test func stagePatchRecordsItsHunkCount() throws {
    let repo = try twoFileRepo()
    defer { repo.destroy() }
    try modifyBoth(repo)
    let file = try #require(try listHunks(at: repo.url.path, area: .unstaged).first)
    let patch = file.headerText + file.hunks.map(\.patchText).joined()

    try stagePatch(patch, at: repo.url.path)

    #expect(try newestLabel(repo) == "1 hunk")
}

@Test func discardPathsRecordsThePaths() throws {
    let repo = try twoFileRepo()
    defer { repo.destroy() }
    try modifyBoth(repo)

    try DiscardChanges.discardPaths(["b.txt", "a.txt"], at: repo.url.path)

    #expect(try newestLabel(repo) == "b.txt +1 more")
}

// MARK: - Stash: the message

@Test func stashRecordsTheMessageAndApplyPopDropRecordTheStashEntry() throws {
    let repo = try twoFileRepo()
    defer { repo.destroy() }
    try modifyBoth(repo)

    try Stash.push(message: "Half-done parser\n\nnotes", includeUntracked: false, at: repo.url.path)
    #expect(try newestLabel(repo) == "Half-done parser")

    let item = try #require(try Stash.list(at: repo.url.path).first)
    // `%gs` folds the message's lines into one (measured, git 2.54.0).
    #expect(item.message == "On main: Half-done parser notes")
    try Stash.apply(oid: item.oid, at: repo.url.path)
    #expect(try newestLabel(repo) == "On main: Half-done parser notes")
    try Stash.drop(oid: item.oid, at: repo.url.path)
    #expect(try newestLabel(repo) == "On main: Half-done parser notes")
}

@Test func stashWithoutAMessageRecordsNoLabel() throws {
    let repo = try twoFileRepo()
    defer { repo.destroy() }
    try modifyBoth(repo)

    try Stash.push(message: nil, includeUntracked: false, at: repo.url.path)

    #expect(try newestLabel(repo) == nil)
}

// MARK: - Refs: the ref name

@Test(arguments: FixtureRepository.RefFormat.supported())
func refOperationsRecordTheRefName(format: FixtureRepository.RefFormat) throws {
    let repo = try twoFileRepo(format)
    defer { repo.destroy() }
    let path = repo.url.path

    _ = try Tag.create(name: "v1.0", commit: "HEAD", at: path, extraEnvironment: hermetic)
    #expect(try newestLabel(repo) == "v1.0")
    _ = try Tag.delete(name: "v1.0", at: path, extraEnvironment: hermetic)
    #expect(try newestLabel(repo) == "v1.0")
    _ = try Branch.create(name: "feature", at: path, extraEnvironment: hermetic)
    #expect(try newestLabel(repo) == "feature")
    _ = try Branch.setUpstream(name: "feature", upstream: "main", at: path, extraEnvironment: hermetic)
    #expect(try newestLabel(repo) == "feature")
    _ = try Branch.rename(old: "feature", new: "topic", at: path, extraEnvironment: hermetic)
    #expect(try newestLabel(repo) == "feature → topic")
    try Checkout.switchBranch(name: "topic", at: path)
    #expect(try newestLabel(repo) == "topic")
    try Checkout.detach(commit: "HEAD", at: path)
    #expect(try newestLabel(repo) == "base")
    try Checkout.switchBranch(name: "main", at: path)
    _ = try Branch.delete(name: "topic", at: path, extraEnvironment: hermetic)
    #expect(try newestLabel(repo) == "topic")
}

// MARK: - Remotes: the remote, or remote/branch

@Test(arguments: FixtureRepository.RefFormat.supported())
func remoteOperationsRecordTheRemoteOrRemoteBranch(format: FixtureRepository.RefFormat) throws {
    let repo = try twoFileRepo(format)
    let bare = try repo.addUpstream()
    defer {
        repo.destroy()
        try? FileManager.default.removeItem(at: bare)
    }
    let path = repo.url.path

    try RemoteSync.fetch(at: path)
    #expect(try newestLabel(repo) == "all remotes")
    try RemoteSync.fetch(remote: "origin", at: path)
    #expect(try newestLabel(repo) == "origin")
    try RemoteSync.prune(remote: "origin", at: path)
    #expect(try newestLabel(repo) == "origin")
    try RemoteSync.pull(at: path)
    #expect(try newestLabel(repo) == "origin/main")
    try RemoteSync.push(at: path)
    #expect(try newestLabel(repo) == "origin/main")

    try Checkout.trackRemote(remoteBranch: "origin/main", name: "mirror", at: path)
    #expect(try newestLabel(repo) == "origin/main")

    try RemoteConfig.rename("origin", to: "upstream", at: path)
    #expect(try newestLabel(repo) == "origin → upstream")
    try RemoteConfig.remove("upstream", at: path)
    #expect(try newestLabel(repo) == "upstream")
}
