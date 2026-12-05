// StagedRenameHunksTests.swift — the staged listing detects renames (#0713)

import Foundation
import Testing
@testable import YardGit

private func base20() -> String {
    (1...20).map { String(format: "line %02d", $0) }.joined(separator: "\n") + "\n"
}

/// `base20()` with line 17 replaced: one hunk, far from the file's start.
private func line17Changed() -> String {
    var lines = (1...20).map { String(format: "line %02d", $0) }
    lines[16] = "line 17 CHANGED"
    return lines.joined(separator: "\n") + "\n"
}

/// `f.txt` committed, then `git mv f.txt g.txt` and, when `edit` is true,
/// line 17 of `g.txt` changed and staged.
private func stagedRenameRepo(
    _ format: FixtureRepository.RefFormat, edit: Bool
) throws -> FixtureRepository {
    var repo = try FixtureRepository(refFormat: format)
    try repo.build([.init("base", files: ["f.txt": base20()])])
    let git = GitProcess()
    try git.run(["mv", "f.txt", "g.txt"], workingDirectory: repo.url.path)
    if edit {
        try repo.writeUntracked(["g.txt": line17Changed()])
        try git.run(["add", "g.txt"], workingDirectory: repo.url.path)
    }
    return repo
}

// MARK: - Listing

@Test(arguments: FixtureRepository.RefFormat.supported())
func aPureStagedRenameIsOneFileWithBothPathsAndNoHunks(format: FixtureRepository.RefFormat) throws {
    let repo = try stagedRenameRepo(format, edit: false)
    defer { repo.destroy() }

    let files = try listHunks(at: repo.url.path, area: .staged)
    #expect(files.map(\.path) == ["g.txt"])
    let file = try #require(files.first)
    #expect(file.oldPath == "f.txt")
    #expect(file.hunks.isEmpty)
    #expect(file.oldMode == nil)
    #expect(file.newMode == nil)
    #expect(file.headerText == """
        diff --git a/f.txt b/g.txt
        similarity index 100%
        rename from f.txt
        rename to g.txt

        """)
}

@Test(arguments: FixtureRepository.RefFormat.supported())
func aStagedRenameWithAnEditCarriesOnlyTheEditedHunk(format: FixtureRepository.RefFormat) throws {
    let repo = try stagedRenameRepo(format, edit: true)
    defer { repo.destroy() }

    let files = try listHunks(at: repo.url.path, area: .staged)
    #expect(files.map(\.path) == ["g.txt"])
    let file = try #require(files.first)
    #expect(file.oldPath == "f.txt")
    let hunk = try #require(file.hunks.first)
    #expect(file.hunks.count == 1)
    #expect(hunk.path == "g.txt")
    #expect(hunk.header == "@@ -14,7 +14,7 @@ line 13")
    #expect(hunk.body == [" line 14", " line 15", " line 16", "-line 17", "+line 17 CHANGED",
                          " line 18", " line 19", " line 20"])
}

/// The async listing the Changes view uses runs the same arguments.
@Test func theAsyncStagedListingDetectsTheRenameToo() async throws {
    let repo = try stagedRenameRepo(.files, edit: true)
    defer { repo.destroy() }

    let files: [FileDiff] = try await listHunks(at: repo.url.path, area: .staged)
    #expect(files.map(\.path) == ["g.txt"])
    #expect(files.first?.oldPath == "f.txt")
}

/// The unstaged listing keeps `--no-renames`: an intent-to-add file and its
/// deleted original *would* pair as a rename there (measured), and staging
/// a hunk under a rename header would rename the file in the index.
@Test func theUnstagedListingStillDoesNotPairAnIntentToAddRename() throws {
    var repo = try FixtureRepository()
    defer { repo.destroy() }
    try repo.build([.init("base", files: ["old.txt": base20()])])
    try FileManager.default.moveItem(
        atPath: repo.url.appending(path: "old.txt").path,
        toPath: repo.url.appending(path: "new.txt").path)
    try GitProcess().run(["add", "-N", "new.txt"], workingDirectory: repo.url.path)

    let files = try listHunks(at: repo.url.path, area: .unstaged)
    #expect(files.map(\.path).sorted() == ["new.txt", "old.txt"])
    #expect(files.allSatisfy { $0.oldPath == nil })
}

// MARK: - Parser

@Test func theParserTakesARenamesPathsFromItsRenameLines() throws {
    let text = """
        diff --git a/my old.txt b/my new.txt
        similarity index 100%
        rename from my old.txt
        rename to my new.txt
        diff --git a/z.txt b/z.txt
        index 1111111111111111111111111111111111111111..2222222222222222222222222222222222222222 100644
        --- a/z.txt
        +++ b/z.txt
        @@ -1 +1 @@
        -z
        +Z

        """
    let files = try HunkParser().parse(text)
    #expect(files.map(\.path) == ["my new.txt", "z.txt"])
    #expect(files.map(\.oldPath) == ["my old.txt", nil])
}

/// Two different `diff --git` sides with no `rename to` line is still the
/// malformed header it always was.
@Test func twoDifferentSidesWithoutARenameLineIsStillMalformed() {
    let text = """
        diff --git a/one.txt b/two.txt
        index 1111111111111111111111111111111111111111..2222222222222222222222222222222222222222 100644

        """
    #expect(throws: HunkParser.Failure.malformedFileHeader("diff --git a/one.txt b/two.txt")) {
        try HunkParser().parse(text)
    }
}

// MARK: - Wire

@Test func aRenamesOldPathRidesTheWire() throws {
    let file = FileDiff(path: "g.txt", oldMode: nil, newMode: nil, isBinary: false,
                        headerText: "h\n", hunks: [], oldPath: "f.txt")
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let json = String(decoding: try encoder.encode(file), as: UTF8.self)
    #expect(json == #"{"headerText":"h\n","hunks":[],"isBinary":false,"oldPath":"f.txt","path":"g.txt"}"#)
}

// MARK: - Unstaging a renamed file's hunk keeps the rename

@Test(arguments: FixtureRepository.RefFormat.supported())
func unstagingARenamesEditHunkKeepsTheRenameStaged(format: FixtureRepository.RefFormat) throws {
    let repo = try stagedRenameRepo(format, edit: true)
    defer { repo.destroy() }
    let path = repo.url.path
    let hunk = try #require(try listHunks(at: path, area: .staged).first?.hunks.first)

    try unstageHunks(ids: [hunk.id], at: path)

    // The rename is still staged, now pure; the edit is back in the worktree.
    let staged = try listHunks(at: path, area: .staged)
    #expect(staged.map(\.path) == ["g.txt"])
    #expect(staged.first?.oldPath == "f.txt")
    #expect(staged.first?.hunks.isEmpty == true)
    let unstaged = try listHunks(at: path, area: .unstaged).flatMap(\.hunks)
    #expect(unstaged.map(\.id) == [hunk.id])
    let status = try GitProcess().run(["status", "--porcelain=v2"], workingDirectory: path).text
    #expect(status.hasPrefix("2 RM "))
}

@Test(arguments: FixtureRepository.RefFormat.supported())
func unstagingARenamesEditLinesKeepsTheRenameStaged(format: FixtureRepository.RefFormat) throws {
    let repo = try stagedRenameRepo(format, edit: true)
    defer { repo.destroy() }
    let path = repo.url.path
    let hunk = try #require(try listHunks(at: path, area: .staged).first?.hunks.first)

    // Body indices 3 and 4: `-line 17` and `+line 17 CHANGED`.
    try unstageLines(hunkID: hunk.id, lines: [3, 4], at: path)

    let staged = try listHunks(at: path, area: .staged)
    #expect(staged.map(\.path) == ["g.txt"])
    #expect(staged.first?.oldPath == "f.txt")
    #expect(staged.first?.hunks.isEmpty == true)
}
