// StampBuildInfoScriptTests.swift
//
// #0700: scripts/stamp-build-info.sh writes the commit, dirty flag, build
// time and configuration into the BUILT Info.plist, and YardUI's BuildInfo
// shows them in the About panel. These tests run the real script against a
// throwaway plist inside a throwaway git repository, and pin the Xcode phase
// that calls it.

import Foundation
import Testing

struct StampBuildInfoScriptTests {

    private var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // YardKitTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // YardKit
            .deletingLastPathComponent()   // repo root
    }

    /// Runs a tool in `directory` and returns its exit status and combined
    /// stdout+stderr. The pipe is drained before waiting.
    @discardableResult
    private func run(_ tool: String, _ arguments: [String], in directory: URL? = nil) throws -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        if let directory { process.currentDirectoryURL = directory }
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    private func makeScratch() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("stamp-build-info-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// A repository with one commit holding `tracked.txt`.
    private func makeRepository(in dir: URL) throws {
        let git = "/usr/bin/git"
        try #require(try run(git, ["init", "-q"], in: dir).status == 0)
        try Data("one\n".utf8).write(to: dir.appendingPathComponent("tracked.txt"))
        try #require(try run(git, ["add", "tracked.txt"], in: dir).status == 0)
        let commit = try run(git, [
            "-c", "user.name=Test", "-c", "user.email=test@example.com", "-c", "commit.gpgsign=false",
            "commit", "-q", "-m", "one",
        ], in: dir)
        try #require(commit.status == 0, "commit failed: \(commit.output)")
    }

    /// A minimal plist standing in for the built app's Info.plist.
    private func makePlist(in dir: URL) throws -> URL {
        let plist = dir.appendingPathComponent("Info.plist")
        let data = try PropertyListSerialization.data(
            fromPropertyList: ["CFBundleShortVersionString": "1.0"], format: .xml, options: 0)
        try data.write(to: plist)
        return plist
    }

    private func stamp(_ plist: URL, source: URL, configuration: String = "Release") throws -> (status: Int32, output: String) {
        try run("/bin/zsh", [
            repoRoot.appendingPathComponent("scripts/stamp-build-info.sh").path,
            plist.path, source.path, configuration,
        ])
    }

    private func read(_ plist: URL) throws -> [String: Any] {
        let data = try Data(contentsOf: plist)
        return try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    @Test func aCleanRepositoryStampsItsShortCommitAndNotDirty() throws {
        let dir = try makeScratch()
        defer { try? FileManager.default.removeItem(at: dir) }
        let repo = dir.appendingPathComponent("repo")
        try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: true)
        try makeRepository(in: repo)
        let plist = try makePlist(in: dir)

        let result = try stamp(plist, source: repo)
        #expect(result.status == 0, "\(result.output)")

        let sha = try run("/usr/bin/git", ["rev-parse", "--short", "HEAD"], in: repo)
            .output.trimmingCharacters(in: .whitespacesAndNewlines)
        let info = try read(plist)
        #expect(info["SYGitCommit"] as? String == sha)
        #expect(info["SYGitDirty"] as? Bool == false)
        #expect(info["SYBuildConfiguration"] as? String == "Release")
        let date = try #require(info["SYBuildDate"] as? String)
        #expect(date.wholeMatch(of: /\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z/) != nil, "not ISO-8601 UTC: \(date)")
        #expect(info["CFBundleShortVersionString"] as? String == "1.0", "the stamp must not drop existing keys")
    }

    @Test func aTrackedChangeIsDirtyAndAnUntrackedFileIsNot() throws {
        let dir = try makeScratch()
        defer { try? FileManager.default.removeItem(at: dir) }
        let repo = dir.appendingPathComponent("repo")
        try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: true)
        try makeRepository(in: repo)
        let plist = try makePlist(in: dir)

        try Data("scratch\n".utf8).write(to: repo.appendingPathComponent("untracked.txt"))
        #expect(try stamp(plist, source: repo).status == 0)
        #expect(try read(plist)["SYGitDirty"] as? Bool == false, "an untracked file must not mark the build dirty")

        try Data("two\n".utf8).write(to: repo.appendingPathComponent("tracked.txt"))
        #expect(try stamp(plist, source: repo, configuration: "Debug").status == 0)
        let info = try read(plist)
        #expect(info["SYGitDirty"] as? Bool == true)
        #expect(info["SYBuildConfiguration"] as? String == "Debug", "a second stamp must replace, not keep, each key")
    }

    @Test func aDirectoryOutsideGitStampsUnknownAndSucceeds() throws {
        let dir = try makeScratch()
        defer { try? FileManager.default.removeItem(at: dir) }
        let plist = try makePlist(in: dir)

        let result = try stamp(plist, source: dir)
        #expect(result.status == 0, "\(result.output)")
        let info = try read(plist)
        #expect(info["SYGitCommit"] as? String == "unknown")
        #expect(info["SYGitDirty"] as? Bool == false)
    }

    @Test func aMissingPlistIsReportedAndNotCreated() throws {
        let dir = try makeScratch()
        defer { try? FileManager.default.removeItem(at: dir) }
        let plist = dir.appendingPathComponent("Missing.plist")

        let result = try stamp(plist, source: dir)
        #expect(result.status == 0)
        #expect(result.output.contains("nothing stamped"))
        #expect(!FileManager.default.fileExists(atPath: plist.path))
    }

    /// The phase must run after Xcode writes the Info.plist. Declaring the
    /// built plist as an input is what orders it after ProcessInfoPlistFile;
    /// measured without it, an incremental build re-processed the plist after
    /// the stamp and the ad-hoc seal, dropping the keys and breaking the seal.
    @Test func theXcodePhaseRunsEveryBuildAfterTheInfoPlistIsWritten() throws {
        let pbxproj = try String(
            contentsOf: repoRoot.appendingPathComponent("Switchyard.xcodeproj/project.pbxproj"), encoding: .utf8)
        let phase = """
            0700A0000000000000000001 /* Stamp build info */ = {
            \t\t\tisa = PBXShellScriptBuildPhase;
            \t\t\talwaysOutOfDate = 1;
            \t\t\tbuildActionMask = 2147483647;
            \t\t\tfiles = (
            \t\t\t);
            \t\t\tinputPaths = (
            \t\t\t\t"$(TARGET_BUILD_DIR)/$(INFOPLIST_PATH)",
            \t\t\t);
            """
        #expect(pbxproj.contains(phase))
        #expect(pbxproj.contains(#"scripts/stamp-build-info.sh\" \"$TARGET_BUILD_DIR/$INFOPLIST_PATH\" \"$SRCROOT\" \"$CONFIGURATION\""#))
    }
}
