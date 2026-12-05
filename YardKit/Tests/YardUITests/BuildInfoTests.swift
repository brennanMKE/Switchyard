// BuildInfoTests.swift — the About panel's version line (#0700).
//
// The dictionaries mirror what `scripts/stamp-build-info.sh` writes into the
// built Info.plist (measured on a real build; see issues/0700.md).

import Foundation
import Testing
import YardUI

@Suite("BuildInfo")
struct BuildInfoTests {
    private let stamped: [String: Any] = [
        "CFBundleShortVersionString": "1.0",
        "SYGitCommit": "8ac07f96",
        "SYGitDirty": false,
        "SYBuildDate": "2026-12-05T04:12:33Z",
        "SYBuildConfiguration": "Release",
    ]

    @Test func aCleanBuildShowsCommitConfigurationAndUTCTime() {
        let info = BuildInfo(infoDictionary: stamped)
        #expect(info.aboutVersion == "8ac07f96 · Release · 2026-12-05 04:12 UTC")
    }

    @Test func aDirtyBuildMarksTheCommit() {
        var dictionary = stamped
        dictionary["SYGitDirty"] = true
        dictionary["SYBuildConfiguration"] = "Debug"
        let info = BuildInfo(infoDictionary: dictionary)
        #expect(info.commitDescription == "8ac07f96-dirty")
        #expect(info.aboutVersion == "8ac07f96-dirty · Debug · 2026-12-05 04:12 UTC")
    }

    @Test func anUnstampedBundleShowsUnknownForEveryPart() {
        let info = BuildInfo(infoDictionary: ["CFBundleShortVersionString": "1.0"])
        #expect(info.aboutVersion == "unknown · unknown · unknown")
    }

    @Test func aNonGitBuildShowsTheStampedUnknownCommit() {
        var dictionary = stamped
        dictionary["SYGitCommit"] = "unknown"
        let info = BuildInfo(infoDictionary: dictionary)
        #expect(info.aboutVersion == "unknown · Release · 2026-12-05 04:12 UTC")
    }

    @Test func anUnparseableDateIsShownAsStamped() {
        var dictionary = stamped
        dictionary["SYBuildDate"] = "yesterday"
        let info = BuildInfo(infoDictionary: dictionary)
        #expect(info.buildDateDescription == "yesterday")
    }

    @Test func emptyAndWronglyTypedValuesFallBackToUnknown() {
        let info = BuildInfo(infoDictionary: [
            "SYGitCommit": "",
            "SYGitDirty": "true",
            "SYBuildDate": 42,
            "SYBuildConfiguration": "",
        ])
        #expect(info.aboutVersion == "unknown · unknown · unknown")
        #expect(info.isDirty == false)
    }
}
